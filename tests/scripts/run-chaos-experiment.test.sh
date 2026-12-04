#!/bin/bash
# Synthetic-input test for go-chaos-test's runner and target guard. Needs no
# Docker, Go, pytest, Toxiproxy, kubectl or cluster: kubectl, go and pytest are
# fakes on the PATH, and one local HTTP server plays the product and the
# Toxiproxy API.
#
# CHAOS_TEST_SKILL=python-chaos-test runs against python-chaos-test's copy, and
# CHAOS_TEST_SMOKE=1 runs only a few cases (tests/scripts/python-chaos-runner.test.sh
# uses both: python-chaos-copies.test.sh holds the two programs identical).
#
# One case sits out the runner's 60-second wait for a confirmation that never
# comes. It runs in the background against a server of its own while the other
# cases run, and its result is collected with the Chaos Mesh cases.
set -uo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../lib/harness.sh"
SCRIPT="$REPO_ROOT/skills/${CHAOS_TEST_SKILL:-go-chaos-test}/scripts/run-chaos-experiment.sh"
TMP="$(cd "$(mktemp -d)" && pwd -P)"
SERVER_PID=""
SIDE_PID=""
SIDE_CASE=""
cleanup() {
  [ -z "$SIDE_CASE" ] || wait "$SIDE_CASE" 2>/dev/null
  [ -z "$SERVER_PID" ] || kill "$SERVER_PID" 2>/dev/null
  [ -z "$SIDE_PID" ] || kill "$SIDE_PID" 2>/dev/null
  rm -rf "$TMP"
}
trap cleanup EXIT
FAILURES=0
mkdir -p "$TMP/bin" "$TMP/p/tests/chaos" "$TMP/state" "$TMP/home"

cat > "$TMP/bin/kubectl" <<'SH'
#!/bin/bash
# Fake kubectl: the run's kubeconfig view and marker, and a Chaos Mesh object kept as a file.
S="$FAKE_DIR/state"
args=" $* "
case "$args" in
  *" config view "*)
    printf '{"contexts":[{"name":"%s","context":{"cluster":"c"}}],"clusters":[{"name":"c","cluster":{"server":"https://%s"}}]}\n' \
      "${FAKE_CONTEXT:-kind-e2e-run-1}" "${FAKE_SERVER:-127.0.0.1:6443}" ;;
  *" get configmap e2e-run-marker "*)
    if [ -n "${FAKE_NO_MARKER:-}" ]; then echo 'Error from server (NotFound): configmaps "e2e-run-marker" not found' >&2; exit 1; fi
    printf '{"data":{"run-id":"%s","endpoint.api":"%s","endpoint.toxiproxy":"%s"}}\n' \
      "${FAKE_MARKER_RUN:-run-1}" "${FAKE_ENDPOINT:-$(cat "$FAKE_DIR/addr")}" "$(cat "$FAKE_DIR/addr")" ;;
  *" create --dry-run=client "*) cat "${@: -1}" ;;
  *" apply -f "*)
    [ -z "${FAKE_APPLY_FAIL:-}" ] || { echo "error: admission webhook denied" >&2; exit 1; }
    touch "$S/mesh"; echo "applied" ;;
  *" get PodChaos "* | *" get NetworkChaos "*)
    if [ -f "$S/mesh" ]; then
      status=True; [ -z "${FAKE_NOT_INJECTED:-}" ] || status=False
      printf '{"status":{"conditions":[{"type":"Selected","status":"True"},{"type":"AllInjected","status":"%s"}]}}\n' "$status"
    else
      echo 'Error from server (NotFound): not found' >&2; exit 1
    fi ;;
  *" delete PodChaos "* | *" delete NetworkChaos "*)
    [ -n "${FAKE_DELETE_STUCK:-}" ] || rm -f "$S/mesh"; echo deleted ;;
  *) echo "fake kubectl: unexpected $*" >&2; exit 1 ;;
esac
SH
cat > "$TMP/bin/go" <<'SH'
#!/bin/bash
# Fake go: prints what FAKE_GO asks for and exits as a go test would.
case "${FAKE_GO:-pass}" in
  pass) echo "ok  	example.com/p/internal/tides	1.2s"; exit 0 ;;
  fail) echo "--- FAIL: TestChaos_BreakerTransitions (0.8s)"; echo "    x_test.go:9: after 5 consecutive failures: breaker is closed, want open"; exit 1 ;;
  invalid) echo "    x_test.go:9: CHAOS-INVALID: adding toxic \"t\" to \"tides\": AddToxic: HTTP 400: invalid toxic type (no fault was injected)"; exit 1 ;;
  left) echo "    x_test.go:9: CHAOS-FAULT-LEFT: toxic \"t\" is still listed on \"tides\" after removal"; exit 1 ;;
  none) echo "ok  	example.com/p/internal/tides	0.1s [no tests to run]"; exit 0 ;;
esac
SH
cat > "$TMP/bin/pytest" <<'SH'
#!/bin/bash
# Fake pytest: records what it was given, prints what FAKE_PYTEST asks for, writes the JUnit report pytest would.
junit=""
for a in "$@"; do case "$a" in --junitxml=*) junit="${a#--junitxml=}" ;; esac; done
printf 'args=%s\naddopts=%s\nexperiment=%s\n' "$*" "${PYTEST_ADDOPTS-unset}" "${CHAOS_EXPERIMENT_ID-unset}" > "$FAKE_DIR/pytest-seen"
report() { [ -z "$junit" ] || printf '<?xml version="1.0"?><testsuites><testsuite name="pytest" tests="%s" failures="%s" errors="%s" skipped="%s"/></testsuites>\n' "$1" "$2" "$3" "$4" > "$junit"; }
case "${FAKE_PYTEST:-pass}" in
  pass) report 3 0 0 0; echo "3 passed in 4.1s"; exit 0 ;;
  fail) report 3 1 0 0; echo "E   Failed: after 5 consecutive failed call(s) (threshold 5): breaker is closed, want opened"; echo "1 failed, 2 passed"; exit 1 ;;
  invalid) report 1 1 0 0; echo "CHAOS-INVALID: adding toxic 'misspelt' to 'stations': Toxiproxy answered 400 (no fault was injected)"
           echo "FAILED tests/chaos/test_x.py::test_t - CHAOS-INVALID: adding toxic 'misspelt' to 'stations': Toxiproxy answered 400 (no fault was injected)"; exit 1 ;;
  refused) report 1 0 1 0; echo "CHAOS-REFUSED: a chaos experiment starts only through run-chaos-experiment.sh"; exit 1 ;;
  left) report 1 0 1 0; echo "CHAOS-FAULT-LEFT: toxic 'stations-latency' is still listed on 'stations' after removal"; exit 1 ;;
  none) report 0 0 0 0; echo "no tests ran in 0.01s"; exit 5 ;;
  skipped) report 2 0 0 2; echo "2 skipped in 0.02s"; exit 0 ;;
  someskipped) report 3 0 0 1; echo "2 passed, 1 skipped in 0.02s"; exit 0 ;;
  collect) report 1 0 1 0; echo "ERROR collecting tests/chaos/test_x.py"; exit 2 ;;
  noreport) echo "3 passed"; exit 0 ;;
esac
SH
chmod +x "$TMP/bin/kubectl" "$TMP/bin/go" "$TMP/bin/pytest"

# One server: the product's endpoint (good, bad, or bad while a fault is active), the Toxiproxy API and the statement marker.
cat > "$TMP/server.py" <<'PY'
import http.server, json, os, socketserver, sys, time
folder = sys.argv[1]
toxics = []
ever_faulted = [False]

def setting(name):
    path = os.path.join(folder, name)
    return open(path).read().strip() if os.path.exists(path) else ""

class Handler(http.server.BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def reply(self, code, body):
        data = body if isinstance(body, bytes) else json.dumps(body).encode()
        self.send_response(code)
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def do_GET(self):
        if self.path == "/v1/window":
            mode = setting("mode")
            active = bool(toxics) or os.path.exists(os.path.join(folder, "state", "mesh"))
            if active and mode == "slow-after":
                ever_faulted[0] = True
            if mode == "slow-after" and ever_faulted[0] and not active:
                time.sleep(0.7)  # healthy (under 800 ms) but too slow for the probe to keep 2 a second over a 2 s window
            if mode == "degrade" and active:
                self.send_response(200)
                self.send_header("X-Degraded", "stale")
                self.send_header("Content-Length", "2")
                self.end_headers()
                self.wfile.write(b"{}")
                return
            self.reply(503 if mode == "bad" or (mode == "bad-when-fault" and active) else 200, b"{}")
        elif self.path == "/.well-known/chaos-statement":
            marker = setting("marker")
            self.reply(200, {"statement_id": marker}) if marker else self.reply(404, b"no")
        elif self.path.endswith("/toxics"):
            self.reply(200, toxics)
        elif self.path == "/proxies":
            self.reply(200, {"tides": {"name": "tides", "toxics": toxics}})
        else:
            self.reply(404, b"no")

    def do_POST(self):
        body = json.loads(self.rfile.read(int(self.headers.get("Content-Length", "0"))) or b"null")
        if self.path == "/reset":
            toxics.clear()
            self.reply(204, b"")
            return
        with open(os.path.join(folder, "posts"), "a") as handle:
            handle.write(self.path + "\n")
        if setting("toxic-reject"):
            self.reply(400, {"error": "invalid toxic type", "status": 400})
            return
        toxics.append(body)
        self.reply(200, body)

    def do_DELETE(self):
        if not setting("delete-stuck"):
            toxics[:] = [t for t in toxics if not self.path.endswith("/" + t["name"])]
        self.reply(204, b"")

class LoopbackServer(http.server.HTTPServer):
    # HTTPServer.server_bind looks up the host's full name (socket.getfqdn),
    # which takes tens of seconds on a macOS machine with no reverse DNS.
    def server_bind(self):
        socketserver.TCPServer.server_bind(self)
        self.server_name, self.server_port = self.server_address[:2]

server = LoopbackServer(("127.0.0.1", 0), Handler)
open(os.path.join(folder, "port"), "w").write(str(server.server_address[1]))
server.serve_forever()
PY
# start_server <folder>: sets STARTED_PID and writes <folder>/addr.
start_server() {
  local folder="$1" port
  echo good > "$folder/mode"
  python3 -I "$TMP/server.py" "$folder" &
  STARTED_PID=$!
  python3 -I - "$folder/port" <<'PY'
import os, sys, time
deadline = time.time() + 20
while time.time() < deadline and not (os.path.exists(sys.argv[1]) and open(sys.argv[1]).read().strip()):
    time.sleep(0.05)
PY
  port="$(cat "$folder/port" 2>/dev/null)"
  if [[ -z "$port" ]]; then echo "FAIL: the fake server did not start"; exit 1; fi
  printf '127.0.0.1:%s' "$port" > "$folder/addr"
}
start_server "$TMP"
SERVER_PID="$STARTED_PID"
PORT="$(cat "$TMP/port")"

# Fixtures: experiments, manifests (JSON, which kubectl reads too), statements.
python3 -I - "$TMP" "$PORT" <<'PY'
import datetime, json, os, sys
tmp, port = sys.argv[1], sys.argv[2]
d = os.path.join(tmp, "p")
steady = {"slo_id": "SLO-01", "sli": "share of window requests answered 200 in under 800 ms", "endpoint": "api", "path": "/v1/window",
          "good_statuses": [200], "under_ms": 800, "objective": 0.99, "probe_per_second": 2, "window_seconds": 2}
base = {"experiment_id": "toxic", "pattern": "graceful-degradation", "hypothesis": "users still get a window", "blast_radius": "the tides proxy",
        "steady_state": steady, "fault_seconds": 2, "abort": {"sli_below": 0.9, "over_seconds": 1, "max_seconds": 10},
        "recovery": {"within_seconds": 10},
        "fault": {"tool": "toxiproxy", "endpoint": "toxiproxy", "proxy": "tides",
                  "toxic": {"name": "tides-latency", "type": "latency", "stream": "downstream", "attributes": {"latency": 2000}}}}
def write(name, data):
    json.dump(data, open(os.path.join(d, name), "w"))
write("toxic.json", base)
write("marked.json", dict(base, experiment_id="marked", steady_state=dict(steady, fault_header="X-Degraded")))
write("slow.json", dict(base, fault_seconds=30, abort={"sli_below": 0.9, "over_seconds": 1, "max_seconds": 40}))
write("slow-probe.json", dict(base, recovery={"within_seconds": 5}))
mesh = {"apiVersion": "chaos-mesh.org/v1alpha1", "kind": "PodChaos", "metadata": {"name": "kill", "namespace": "harbour"},
        "spec": {"action": "pod-kill", "mode": "one", "selector": {"namespaces": ["harbour"], "labelSelectors": {"app": "harbour"}}}}
write("mesh.json", dict(base, experiment_id="mesh", fault={"tool": "chaos-mesh", "manifest": os.path.join(d, "kill.json")}))
write("kill.json", mesh)
bad = json.loads(json.dumps(mesh)); bad["spec"]["scheduler"] = {"cron": "@once"}; write("old.json", bad)
write("mesh-old.json", dict(base, experiment_id="old", fault={"tool": "chaos-mesh", "manifest": os.path.join(d, "old.json")}))
wide = json.loads(json.dumps(mesh)); wide["spec"]["selector"]["namespaces"] = ["harbour", "tenant-acme"]; write("wide.json", wide)
write("mesh-wide.json", dict(base, experiment_id="wide", fault={"tool": "chaos-mesh", "manifest": os.path.join(d, "wide.json")}))
net = json.loads(json.dumps(mesh)); net["kind"] = "NetworkChaos"; net["spec"]["action"] = "delay"; write("net.json", net)
write("mesh-net.json", dict(base, experiment_id="net", fault={"tool": "chaos-mesh", "manifest": os.path.join(d, "net.json")}))
go = {"experiment_id": "patterns", "pattern": "circuit-breaker", "hypothesis": "h", "blast_radius": "the go test process",
      "abort": {"max_seconds": 60}, "fault": {"tool": "go-test", "command": "go test -tags chaos -count=1 ./internal/...", "reset_toxiproxy": "toxiproxy"}}
write("go.json", go)
write("go-cached.json", dict(go, fault={"tool": "go-test", "command": "go test -tags chaos ./internal/..."}))
write("go-retried.json", dict(go, fault={"tool": "go-test", "command": "gotestsum --rerun-fails -- go test -tags chaos -count=1 ./..."}))
pyc = "pytest tests/chaos -m chaos -p no:cacheprovider -p no:rerunfailures -o addopts=\"\" --tb=short"
py = dict(go, experiment_id="py-patterns", fault={"tool": "pytest", "command": pyc, "reset_toxiproxy": "toxiproxy"})
write("py.json", py)
for name, command in (("py-cache", pyc.replace(" -p no:cacheprovider", "")), ("py-rerun", pyc.replace(" -p no:rerunfailures", "")),
                      ("py-addopts", pyc.replace(' -o addopts=""', "")), ("py-nomarker", pyc.replace(" -m chaos", "")),
                      ("py-notchaos", pyc.replace("-m chaos", '-m "not chaos"')), ("py-reruns", pyc + " --reruns 2"),
                      ("py-notpytest", "make chaos")):
    write(name + ".json", dict(py, fault={"tool": "pytest", "command": command}))
now = datetime.datetime.now(datetime.timezone.utc)
statement = {"statement_id": "verify-1", "product": "p", "base_url": f"http://127.0.0.1:{port}", "toxiproxy_api": f"http://127.0.0.1:{port}",
             "purpose": "verify the fallback", "blast_radius": "the tides proxy",
             "faults": [{"tool": "toxiproxy", "proxy": "tides", "type": "latency", "max_attributes": {"latency": 2000}}],
             "abort": {"sli_below": 0.9, "over_seconds": 1, "max_seconds": 10},
             "impact": {k: "none" for k in ("other_users", "other_teams", "dependent_systems", "third_parties", "data", "cost")},
             "how_to_stop": "Ctrl-C", "watched_by": "test-strategist",
             "window_start": (now - datetime.timedelta(minutes=5)).strftime("%Y-%m-%dT%H:%M:%SZ"),
             "window_end": (now + datetime.timedelta(hours=1)).strftime("%Y-%m-%dT%H:%M:%SZ"),
             "marker": "served", "approved_by": "Product owner", "approved_on": str(now.date()), "expires_on": str(now.date())}
def st(name, **change):
    data = json.loads(json.dumps(statement)); data.update(change); write(name, data)
st("statement.json")
st("unsigned.json", approved_by="")
st("expired.json", expires_on=str(now.date() - datetime.timedelta(days=1)))
st("lapseless.json", expires_on="")
st("single.json", expires_on="", single_use_run_id="run-77")
st("narrow.json", faults=[{"tool": "toxiproxy", "proxy": "tides", "type": "latency", "max_attributes": {"latency": 500}}])
st("other-type.json", faults=[{"tool": "toxiproxy", "proxy": "tides", "type": "timeout", "max_attributes": {"timeout": 1}}])
st("strict.json", abort={"sli_below": 0.95, "over_seconds": 1, "max_seconds": 10})
st("closed.json", window_end=(now + datetime.timedelta(seconds=30)).strftime("%Y-%m-%dT%H:%M:%SZ"))
st("noimpact.json", impact={"other_users": "none"})
st("remote.json", base_url="http://api.staging.example.com")
PY
printf '{}' > "$TMP/kubeconfig"

# run <name> <expected exit> <expected regex> [VAR=value ...] -- <runner arguments>
run() {
  local name="$1" want="$2" pattern="$3"; shift 3
  local envs=()
  while [ "$#" -gt 0 ] && [ "$1" != "--" ]; do envs+=("$1"); shift; done
  shift
  local out code
  out="$(cd "$TMP/p" && env -i PATH="$TMP/bin:/usr/bin:/bin" HOME="$TMP/home" FAKE_DIR="$TMP" ${envs[@]+"${envs[@]}"} \
         /bin/bash "$SCRIPT" "$@" --out "${OUT_DIR:-$TMP/out}" 2>&1)"
  code=$?
  if [ "$code" -eq "$want" ] && grep -E "$pattern" > /dev/null <<<"$out"; then
    echo "PASS: $name"
  else
    echo "FAIL: $name (exit $code, want $want; pattern '$pattern')"
    printf '%s\n' "$out" | sed 's/^/    /' | head -12
    FAILURES=$((FAILURES + 1))
  fi
}
expect() {
  local name="$1"; shift
  if "$@"; then echo "PASS: $name"; else echo "FAIL: $name"; FAILURES=$((FAILURES + 1)); fi
}
no_toxic_posted() { [ ! -s "$TMP/posts" ]; }
no_toxic_left() { python3 -I -c 'import json, sys, urllib.request
sys.exit(0 if json.load(urllib.request.urlopen(sys.argv[1])) == [] else 1)' "http://127.0.0.1:$PORT/proxies/tides/toxics"; }
no_mesh_left() { [ ! -f "$TMP/state/mesh" ]; }
CLUSTER=(E2E_RUN_ID=run-1 "E2E_KUBECONFIG=$TMP/kubeconfig")
X="$TMP/p"

if [[ -n "${CHAOS_TEST_SMOKE:-}" ]]; then
  run "smoke: started by hand is refused" 3 "REFUSED: E2E_RUN_ID and E2E_KUBECONFIG are not set" -- --experiment "$X/toxic.json"
  run "smoke: toxiproxy pass, removal verified" 0 "Fault removal: DELETE answered 204; the proxy no longer lists the toxic" "${CLUSTER[@]}" -- --experiment "$X/toxic.json"
  expect "smoke: no toxic left" no_toxic_left
  run "smoke: pytest passes" 0 "every pattern assertion held \(3 pytest test" "${CLUSTER[@]}" -- --experiment "$X/py.json"
  if [[ $FAILURES -eq 0 ]]; then echo "PASS: run-chaos-experiment (smoke)"; exit 0; else echo "FAIL: $FAILURES case(s)"; exit 1; fi
fi

# The 60-second case, started now and collected below.
SIDE="$TMP/side"
mkdir -p "$SIDE/state"
start_server "$SIDE"
SIDE_PID="$STARTED_PID"
side_case() {
  OUT_DIR="$SIDE/out"
  run "chaos mesh never reports AllInjected" 4 "the fault was never confirmed active" \
    "${CLUSTER[@]}" FAKE_NOT_INJECTED=1 "FAKE_DIR=$SIDE" -- --experiment "$X/mesh.json"
  expect "the unconfirmed object was still removed" test ! -f "$SIDE/state/mesh"
}
side_case > "$SIDE/log" 2>&1 &
SIDE_CASE=$!

# --- where: only this run's throwaway cluster, by default
run "started by hand, nothing set" 3 "REFUSED: E2E_RUN_ID and E2E_KUBECONFIG are not set" -- --experiment "$X/toxic.json"
run "the caller's own kubeconfig" 3 "REFUSED: E2E_KUBECONFIG is the caller's own kubeconfig" "${CLUSTER[@]}" "KUBECONFIG=$TMP/kubeconfig" -- --experiment "$X/toxic.json"
run "kubeconfig of another cluster" 3 "REFUSED: the kubeconfig has no context kind-e2e-run-1" "${CLUSTER[@]}" FAKE_CONTEXT=kind-staging -- --experiment "$X/toxic.json"
run "API server on another machine" 3 "REFUSED: .*10.0.0.8:6443\) is not on this machine" "${CLUSTER[@]}" FAKE_SERVER=10.0.0.8:6443 -- --experiment "$X/toxic.json"
run "cluster with no run marker" 3 "REFUSED: the cluster's run marker says run \"None\"" "${CLUSTER[@]}" FAKE_NO_MARKER=1 -- --experiment "$X/toxic.json"
run "marker of another run" 3 "REFUSED: .*says run \"someone-else\", this run is \"run-1\"" "${CLUSTER[@]}" FAKE_MARKER_RUN=someone-else -- --experiment "$X/toxic.json"
run "endpoint that is a host name" 3 "REFUSED: .*no loopback address for endpoint \"api\"" "${CLUSTER[@]}" FAKE_ENDPOINT=api.staging.example:443 -- --experiment "$X/toxic.json"
expect "nothing was injected by any refusal" no_toxic_posted

# --- the experiment and the manifest
run "a cached go test is no run" 2 "must carry -count=1" "${CLUSTER[@]}" -- --experiment "$X/go-cached.json"
run "a retried go test" 2 "never retried" "${CLUSTER[@]}" -- --experiment "$X/go-retried.json"
run "the removed scheduler field" 2 "spec.scheduler was removed in Chaos Mesh 2.0" "${CLUSTER[@]}" -- --experiment "$X/mesh-old.json"
run "a selector reaching a tenant namespace" 2 "must be exactly the experiment's own namespace" "${CLUSTER[@]}" -- --experiment "$X/mesh-wide.json"
run "a sustained fault with no duration" 2 "spec.duration is required" "${CLUSTER[@]}" -- --experiment "$X/mesh-net.json"

# --- verdicts
echo bad > "$TMP/mode"
run "steady state does not hold before injection" 4 "did not hold before injection.*nothing was injected" "${CLUSTER[@]}" -- --experiment "$X/toxic.json"
expect "no toxic was posted for it" no_toxic_posted
echo good > "$TMP/mode"
echo yes > "$TMP/toxic-reject"
run "toxic rejected: never injected" 4 "the fault was never injected: Toxiproxy answered 400" "${CLUSTER[@]}" -- --experiment "$X/toxic.json"
rm -f "$TMP/toxic-reject"
run "toxiproxy pass, removal verified" 0 "Fault removal: DELETE answered 204; the proxy no longer lists the toxic" "${CLUSTER[@]}" -- --experiment "$X/toxic.json"
expect "no toxic left after the pass" no_toxic_left
expect "the result records no retry" grep -q '"retries": 0' "$TMP/out/toxic-result.json"
run "fault never reached the measured path" 4 "no answer during the fault carried X-Degraded" "${CLUSTER[@]}" -- --experiment "$X/marked.json"
echo degrade > "$TMP/mode"
run "fault reached the measured path" 0 "== PASS: chaos experiment marked" "${CLUSTER[@]}" -- --experiment "$X/marked.json"
expect "the degraded answers were counted" grep -q '"during": [1-9]' "$TMP/out/marked-result.json"
echo bad-when-fault > "$TMP/mode"
run "abort fires, fault removed" 1 "abort condition: .* below 0.9; the fault was removed at once" "${CLUSTER[@]}" -- --experiment "$X/slow.json"
expect "no toxic left after the abort" no_toxic_left
echo good > "$TMP/mode"
echo yes > "$TMP/delete-stuck"
run "removal that cannot be verified" 5 "THE FAULT MAY STILL BE ACTIVE" "${CLUSTER[@]}" -- --experiment "$X/toxic.json"
rm -f "$TMP/delete-stuck"
# A healthy product answered too slowly for the probe's own pace after removal:
# recovery cannot be judged, which is INVALID, never a FAIL of the product.
echo slow-after > "$TMP/mode"
run "a probe that cannot keep pace is INVALID" 4 "the probe never kept its own pace" "${CLUSTER[@]}" -- --experiment "$X/slow-probe.json"
expect "no toxic left after the slow probe" no_toxic_left
echo good > "$TMP/mode"
python3 -I -c 'import urllib.request, sys; urllib.request.urlopen(urllib.request.Request(sys.argv[1], method="POST", data=b"{}"))' "http://127.0.0.1:$PORT/reset"

# interruption while the fault is active
( cd "$X" && env -i PATH="$TMP/bin:/usr/bin:/bin" HOME="$TMP/home" FAKE_DIR="$TMP" "${CLUSTER[@]}" \
    /bin/bash "$SCRIPT" --experiment "$X/slow.json" --out "$TMP/out" > "$TMP/int.log" 2>&1 ) &
RUNNER=$!
python3 -I - "$TMP/int.log" <<'PY'
import sys, time
deadline = time.time() + 30
while time.time() < deadline and "fault confirmed active" not in open(sys.argv[1]).read():
    time.sleep(0.1)
PY
pkill -INT -f "$X/slow.json" 2>/dev/null
wait "$RUNNER"
CODE=$?
expect "interrupted: exit 130" test "$CODE" -eq 130
expect "interrupted: removal verified" grep -q "interrupted while the fault was active" "$TMP/int.log"
expect "no toxic left after the interruption" no_toxic_left

# --- Chaos Mesh
run "chaos mesh pass, object gone" 0 "Fault removal: kubectl delete exit 0; the object is gone \(Chaos Mesh recovers" "${CLUSTER[@]}" -- --experiment "$X/mesh.json"
expect "no chaos object left" no_mesh_left
wait "$SIDE_CASE"
SIDE_CASE=""
cat "$SIDE/log"
FAILURES=$((FAILURES + $(grep -c '^FAIL:' "$SIDE/log")))
expect "both results of the background case arrived" test "$(grep -c '^PASS:\|^FAIL:' "$SIDE/log")" -eq 2
run "chaos mesh apply refused" 4 "the fault was never injected: error: admission webhook denied" "${CLUSTER[@]}" FAKE_APPLY_FAIL=1 -- --experiment "$X/mesh.json"
run "chaos mesh object that will not go" 5 "THE FAULT MAY STILL BE ACTIVE.*kubectl delete PodChaos kill -n harbour" "${CLUSTER[@]}" FAKE_DELETE_STUCK=1 -- --experiment "$X/mesh.json"
rm -f "$TMP/state/mesh"

# --- go test
run "go test passes" 0 "== PASS: chaos experiment patterns" "${CLUSTER[@]}" -- --experiment "$X/go.json"
run "go test assertion fails" 1 "go test exited 1: a pattern assertion failed" "${CLUSTER[@]}" FAKE_GO=fail -- --experiment "$X/go.json"
run "go test reports its fault never injected" 4 "^   adding toxic .*AddToxic: HTTP 400" "${CLUSTER[@]}" FAKE_GO=invalid -- --experiment "$X/go.json"
run "go test reports a fault left" 5 "could not verify its fault's removal" "${CLUSTER[@]}" FAKE_GO=left -- --experiment "$X/go.json"
run "go test that ran nothing" 4 "ran no test" "${CLUSTER[@]}" FAKE_GO=none -- --experiment "$X/go.json"

# --- pytest
run "pytest: no cache plugin switch" 2 "must carry -p no:cacheprovider" "${CLUSTER[@]}" -- --experiment "$X/py-cache.json"
run "pytest: no rerun plugin switch" 2 "must carry -p no:rerunfailures" "${CLUSTER[@]}" -- --experiment "$X/py-rerun.json"
run "pytest: addopts not cleared" 2 "must carry -o addopts" "${CLUSTER[@]}" -- --experiment "$X/py-addopts.json"
run "pytest: no chaos marker" 2 "must select the chaos marker" "${CLUSTER[@]}" -- --experiment "$X/py-nomarker.json"
run "pytest: everything but chaos" 2 "must select the chaos marker" "${CLUSTER[@]}" -- --experiment "$X/py-notchaos.json"
run "pytest: retried" 2 "no --reruns" "${CLUSTER[@]}" -- --experiment "$X/py-reruns.json"
run "pytest: not a pytest command" 2 "a pytest command" "${CLUSTER[@]}" -- --experiment "$X/py-notpytest.json"
run "pytest: started by hand" 3 "REFUSED: E2E_RUN_ID and E2E_KUBECONFIG are not set" -- --experiment "$X/py.json"
expect "pytest: nothing ran on a refusal" test ! -e "$TMP/pytest-seen"
run "pytest passes" 0 "every pattern assertion held \(3 pytest test" "${CLUSTER[@]}" PYTEST_ADDOPTS="--reruns 3" -- --experiment "$X/py.json"
expect "pytest: PYTEST_ADDOPTS cleared" grep -q "^addopts=unset$" "$TMP/pytest-seen"
expect "pytest: CHAOS_EXPERIMENT_ID given" grep -q "^experiment=py-patterns$" "$TMP/pytest-seen"
expect "pytest: the report goes where the runner reads it" grep -q -- "--junitxml=$TMP/out/py-patterns-junit.xml" "$TMP/pytest-seen"
run "pytest assertion fails" 1 "pytest: 1 failed, 0 error\(s\) of 3" "${CLUSTER[@]}" FAKE_PYTEST=fail -- --experiment "$X/py.json"
run "pytest reports its fault never injected" 4 "^   adding toxic 'misspelt'.*Toxiproxy answered 400" "${CLUSTER[@]}" FAKE_PYTEST=invalid -- --experiment "$X/py.json"
run "pytest reports a refusal" 3 "== REFUSED.*" "${CLUSTER[@]}" FAKE_PYTEST=refused -- --experiment "$X/py.json"
run "pytest reports a fault left" 5 "could not verify its fault's removal" "${CLUSTER[@]}" FAKE_PYTEST=left -- --experiment "$X/py.json"
run "pytest collected nothing (exit 5)" 4 "pytest collected no test \(exit 5\)" "${CLUSTER[@]}" FAKE_PYTEST=none -- --experiment "$X/py.json"
run "pytest skipped every test" 4 "pytest skipped 2 of 2 test\(s\)" "${CLUSTER[@]}" FAKE_PYTEST=skipped -- --experiment "$X/py.json"
run "pytest skipped one test" 4 "pytest skipped 1 of 3 test\(s\)" "${CLUSTER[@]}" FAKE_PYTEST=someskipped -- --experiment "$X/py.json"
run "pytest collection error" 4 "pytest exited 2 outside a test" "${CLUSTER[@]}" FAKE_PYTEST=collect -- --experiment "$X/py.json"
run "pytest wrote no report" 4 "wrote no readable report" "${CLUSTER[@]}" FAKE_PYTEST=noreport -- --experiment "$X/py.json"
rm -f "$TMP/pytest-seen"
run "statement: pytest is refused outside the throwaway cluster" 3 "an in-process test \(go test or pytest\)" -- --experiment "$X/py.json" --statement "$X/statement.json"
expect "pytest: nothing ran under a statement" test ! -e "$TMP/pytest-seen"

# --- another system: only under the product owner's signed chaos statement
rm -f "$TMP/posts"
echo verify-1 > "$TMP/marker"
S=(--experiment "$X/toxic.json" --statement)
run "statement: unsigned" 3 "REFUSED: the chaos statement has no approved_by" -- "${S[@]}" "$X/unsigned.json"
run "statement: expired" 3 "REFUSED: the chaos statement expired on" -- "${S[@]}" "$X/expired.json"
run "statement: never lapses" 3 "neither expires_on nor single_use_run_id" -- "${S[@]}" "$X/lapseless.json"
run "statement: for another run" 3 "for run \"run-77\" only" CHAOS_RUN_ID=run-1 -- "${S[@]}" "$X/single.json"
run "statement: impact not stated" 3 "has no impact.other_teams" -- "${S[@]}" "$X/noimpact.json"
run "statement: fault beyond what was signed" 3 "latency \(2000\) exceeds what the chaos statement allows \(500\)" -- "${S[@]}" "$X/narrow.json"
run "statement: fault type not signed" 3 "does not allow a latency toxic" -- "${S[@]}" "$X/other-type.json"
run "statement: abort looser than signed" 3 "abort conditions are looser" -- "${S[@]}" "$X/strict.json"
run "statement: run does not fit the window" 3 "would not fit inside the statement's window" -- "${S[@]}" "$X/closed.json"
run "statement: plain http to another host" 3 "must be https" -- "${S[@]}" "$X/remote.json"
run "statement: chaos mesh is refused outside the throwaway cluster" 3 "runs only in the run's own throwaway cluster" -- --experiment "$X/mesh.json" --statement "$X/statement.json"
echo someone-else > "$TMP/marker"
run "statement: marker names another statement" 3 "serves statement \"someone-else\"" -- "${S[@]}" "$X/statement.json"
expect "nothing was injected by any statement refusal" no_toxic_posted
echo verify-1 > "$TMP/marker"
run "statement: signed, within limits" 0 "== PASS: chaos experiment toxic .*named in chaos statement verify-1" -- "${S[@]}" "$X/statement.json"
expect "the statement is recorded verbatim" grep -q '"statement_id": "verify-1"' "$TMP/out/toxic-result.json"

if [[ $FAILURES -eq 0 ]]; then echo "PASS: run-chaos-experiment"; else echo "FAIL: $FAILURES case(s)"; exit 1; fi
