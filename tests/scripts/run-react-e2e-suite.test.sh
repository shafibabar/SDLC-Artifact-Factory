#!/bin/bash
# Test for react-e2e-testing's run-react-e2e-suite.sh with fake kubectl, npx and
# docker on the PATH: no Node, browser, Docker or cluster is needed. It checks
# the guard (refusals, exit 3), the runtime configuration it applies, the
# arguments it refuses, the verdict it returns, and the pinned container it
# starts and removes for the visual selection.
set -uo pipefail
unset RUNNER_ENVIRONMENT RUNNER_NAME
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../lib/harness.sh"
SKILL="$REPO_ROOT/skills/react-e2e-testing/scripts"
TMP="$(cd "$(mktemp -d)" && pwd -P)"
cleanup() {
  [ -f "$TMP/listener.pid" ] && kill "$(cat "$TMP/listener.pid")" 2>/dev/null
  rm -rf "$TMP"
}
trap cleanup EXIT
FAILURES=0
export FAKE="$TMP/fake"
mkdir -p "$TMP/bin" "$FAKE"

# kubectl: answers the context's server and the run marker from $FAKE files; records every call.
cat > "$TMP/bin/kubectl" <<'FAKEK'
#!/bin/bash
echo "kubectl $*" >> "$FAKE/calls"
ctx=""; args=("$@")
for ((i = 0; i < ${#args[@]}; i++)); do [ "${args[$i]}" = "--context" ] && ctx="${args[$((i + 1))]}"; done
[ "$ctx" = "kind-e2e-$(cat "$FAKE/run")" ] || { echo "error: context $ctx not found" >&2; exit 1; }
case "$*" in
  *"config view"*) cat "$FAKE/server" ;;
  *"get configmap e2e-run-marker"*) cat "$FAKE/marker" ;;
  *"get deployments"*) for r in shell api; do case "$*" in *"instance=$r"*) echo "app/$r" ;; esac; done ;;
  *"set env"* | *"rollout status"*) ;;
esac
FAKEK
# npx: writes a Playwright JSON report and one axe result as the suite would.
cat > "$TMP/bin/npx" <<'FAKEN'
#!/bin/bash
echo "npx $* selection=$E2E_SELECTION server=${E2E_PLAYWRIGHT_SERVER:-}" >> "$FAKE/calls"
python3 -I - "$E2E_RESULTS_DIR" "$E2E_SELECTION" "${FAKE_STATUS:-expected}" <<'PY'
import json, os, sys
d, sel, status = sys.argv[1:4]
target = json.load(open(os.path.join(d, "browser-target.json")))
res = [{"retry": 0, "status": "passed" if status == "expected" else "failed", "annotations": [{"type": "trace-id", "description": "ab" * 16}]}]
report = {"config": {"metadata": {"runId": target["runId"], "baseURL": target["web"]}},
          "suites": [{"title": "x", "file": "x", "specs": [{"title": "AC-US-1.1 borrow", "tags": [],
                      "tests": [{"projectName": "chromium" if sel != "smoke" else "smoke-chromium", "status": status, "annotations": [], "results": res}]}]}],
          "errors": [], "stats": {}}
json.dump(report, open(os.path.join(d, f"playwright-{sel}.json"), "w"))
os.makedirs(os.path.join(d, "axe", sel), exist_ok=True)
json.dump({"checkpoint": "c", "project": "chromium", "test": "t", "tags": ["wcag2a", "wcag2aa", "wcag21a", "wcag21aa", "wcag22aa"],
           "targetSizeRan": True, "colorContrastRan": True, "violations": [], "incomplete": []},
          open(os.path.join(d, "axe", sel, "c.json"), "w"))
PY
exit "${FAKE_NPX_EXIT:-0}"
FAKEN
# docker: `run` opens the published loopback port so the runner's wait succeeds; `rm` closes it.
cat > "$TMP/bin/docker" <<'FAKED'
#!/bin/bash
echo "docker $*" >> "$FAKE/calls"
case "$1" in
  run)
    port=""; args=("$@")
    for ((i = 0; i < ${#args[@]}; i++)); do [ "${args[$i]}" = "-p" ] && port="${args[$((i + 1))]}"; done
    port="${port#127.0.0.1:}"; port="${port%%:*}"
    python3 -I -c 'import socket, sys, time
s = socket.socket(); s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1); s.bind(("127.0.0.1", int(sys.argv[1]))); s.listen(5)
while True:
    c, _ = s.accept(); c.close()' "$port" > /dev/null 2>&1 &
    echo $! > "$FAKE/../listener.pid"
    echo fakecontainer ;;
  logs) echo "Listening on ws://0.0.0.0:3000/" ;;
  rm) [ -f "$FAKE/../listener.pid" ] && kill "$(cat "$FAKE/../listener.pid")" 2>/dev/null; rm -f "$FAKE/../listener.pid" ;;
esac
FAKED
chmod +x "$TMP/bin/"*

APP="$TMP/app"
mkdir -p "$APP/e2e" "$APP/node_modules/@playwright/test"
cp "$SKILL/run-react-e2e-suite.sh" "$SKILL/check-react-e2e-run.sh" "$APP/e2e/"
printf '{"name":"@playwright/test","version":"1.65.1"}\n' > "$APP/node_modules/@playwright/test/package.json"
printf 'shell|API_BASE_URL=http://{api}\napi|ALLOWED_ORIGINS=http://{web}\n' > "$APP/e2e/web-config.txt"
printf '# q\n' > "$APP/e2e/quarantine.txt"
printf 'apiVersion: v1\n' > "$TMP/kubeconfig"

marker() { # marker <run id in marker> <web endpoint>
  printf '{"data":{"run-id":"%s","endpoint.web":"%s","endpoint.api":"127.0.0.1:41001"}}\n' "$1" "$2" > "$FAKE/marker"
}
reset() {
  : > "$FAKE/calls"; echo "lab-1" > "$FAKE/run"; echo "https://127.0.0.1:6443" > "$FAKE/server"
  marker lab-1 127.0.0.1:41000; rm -rf "$TMP/results"
}

# run <case> <want exit> <want text or -> <env...> -- <args...>
run() {
  local name="$1" want="$2" text="$3"; shift 3
  local envs=() out rc
  while [ "$#" -gt 0 ] && [ "$1" != "--" ]; do envs+=("$1"); shift; done
  shift
  out="$(cd "$APP" && env -i PATH="$TMP/bin:/usr/bin:/bin" HOME="$TMP/home" FAKE="$FAKE" E2E_RESULTS_DIR="$TMP/results" \
    ${envs[@]+"${envs[@]}"} /bin/bash ./e2e/run-react-e2e-suite.sh "$@" 2>&1)"
  rc=$?
  if [ "$rc" -ne "$want" ]; then
    echo "FAIL: $name: exit $rc, wanted $want"; echo "$out" | sed 's/^/    /'; FAILURES=$((FAILURES + 1)); return
  fi
  if [ "$text" != "-" ] && ! grep -F -- "$text" > /dev/null <<< "$out$(cat "$FAKE/calls")"; then
    echo "FAIL: $name: output lacks '$text'"; echo "$out" | sed 's/^/    /'; FAILURES=$((FAILURES + 1)); return
  fi
  echo "PASS: $name"
}
RUN=(E2E_RUN_ID=lab-1 E2E_KUBECONFIG="$TMP/kubeconfig")

reset; run "no run and no smoke address" 3 "REFUSED: no run" -- journeys
reset; run "usage" 2 "usage" -- everything
reset; run "verdict-changing argument" 2 "REFUSED: --retries=2" "${RUN[@]}" -- journeys --retries=2
reset; run "update-snapshots refused" 2 "REFUSED: --update-snapshots" "${RUN[@]}" -- visual --update-snapshots
reset; run "a passing run" 0 "VERDICT: PASS" "${RUN[@]}" -- journeys
run "runtime configuration applied" 0 "set env deployment/shell -n app API_BASE_URL=http://127.0.0.1:41001" "${RUN[@]}" -- journeys
run "allowed origin is the shell's" 0 "ALLOWED_ORIGINS=http://127.0.0.1:41000" "${RUN[@]}" -- journeys
run "rollout awaited" 0 "rollout status deployment/shell" "${RUN[@]}" -- journeys
run "shard passed through" 0 "npx --no-install playwright test --shard=1/2" "${RUN[@]}" -- journeys --shard=1/2
reset; run "a failing test" 1 "FAIL FAILED" "${RUN[@]}" FAKE_STATUS=unexpected FAKE_NPX_EXIT=1 -- journeys
reset; run "playwright failed, checker found nothing" 1 "playwright exited 1" "${RUN[@]}" FAKE_NPX_EXIT=1 -- journeys
reset; run "quarantine selection never blocks on results" 0 "VERDICT: PASS" "${RUN[@]}" FAKE_NPX_EXIT=1 -- quarantine
reset; echo other > "$FAKE/run"; run "another run's id" 3 "no context kind-e2e-lab-1" "${RUN[@]}" -- journeys
reset; marker someone-else 127.0.0.1:41000; run "marker of another run" 3 "run marker says run 'someone-else'" "${RUN[@]}" -- journeys
reset; marker lab-1 10.0.0.7:80; run "marker endpoint not loopback" 3 "not a loopback address" "${RUN[@]}" -- journeys
reset; echo "https://10.20.30.40:6443" > "$FAKE/server"; run "API server elsewhere" 3 "is not on this machine" "${RUN[@]}" -- journeys
reset; mkdir -p "$TMP/home/.kube"; cp "$TMP/kubeconfig" "$TMP/home/.kube/config"
run "caller's kubeconfig" 3 "caller's own kubeconfig" E2E_RUN_ID=lab-1 E2E_KUBECONFIG="$TMP/home/.kube/config" -- journeys
reset; run "deployed smoke over http" 3 "must be an https address" E2E_SMOKE_URL=http://shop.example.invalid -- smoke
reset; run "deployed address, journeys" 3 "REFUSED" E2E_SMOKE_URL=https://shop.example.invalid -- journeys
reset; run "deployed smoke over https" 0 "VERDICT: PASS" E2E_SMOKE_URL=https://shop.example.invalid -- smoke
reset; run "visual starts the pinned container" 0 "mcr.microsoft.com/playwright:v1.65.1-noble" "${RUN[@]}" -- visual
if grep -F "docker rm -f pw-e2e-lab-1-" "$FAKE/calls" > /dev/null; then echo "PASS: visual removes the container by name"; else echo "FAIL: the container was not removed"; FAILURES=$((FAILURES + 1)); fi
if grep -F "server=ws://127.0.0.1:" "$FAKE/calls" > /dev/null; then echo "PASS: visual hands the server to Playwright"; else echo "FAIL: E2E_PLAYWRIGHT_SERVER not set"; FAILURES=$((FAILURES + 1)); fi

if [ "$FAILURES" -eq 0 ]; then echo "PASS: run-react-e2e-suite.sh (all cases)"; exit 0; fi
echo "FAIL: run-react-e2e-suite.sh ($FAILURES cases)"; exit 1
