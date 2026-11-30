#!/bin/bash
# run-react-e2e-suite.sh <journeys|quarantine|smoke|visual> [<playwright arguments>...]
#
# One selection of the Playwright browser suite, run from the web app's root.
# It is a line of E2E_SUITES in e2e/e2e.conf, so the environment script starts
# it inside the run of the throwaway kind cluster. After a promotion it runs
# the read-only smoke selection against the deployed address in E2E_SMOKE_URL.
#
# In a run (E2E_RUN_ID and E2E_KUBECONFIG set by the environment script):
#   1. reads the run marker through the run's own kubeconfig and context and
#      refuses anything that is not this run's cluster (exit 3, REFUSED);
#   2. writes the target to $E2E_RESULTS_DIR/browser-target.json;
#   3. applies e2e/web-config.txt (if present): the run's addresses go into the
#      web apps' runtime configuration with `kubectl set env`, then each
#      rollout is awaited. The values files cannot hold them: the environment
#      script picks free ports for every run;
#   4. runs `npx --no-install playwright test` with E2E_SELECTION set, plus any
#      further arguments (--shard, --workers); arguments that would change what
#      the verdict means (--retries, --update-snapshots, --grep, --project) are refused;
#   5. judges the run with check-react-e2e-run.sh beside this script.
# Environment: E2E_RELEASE_RUN=1 for the release run (all three browsers);
# E2E_FEATURES_DIR (default features) is read when e2e/must-have.txt exists.
# The visual selection starts Playwright's container image, pinned to the
# installed @playwright/test version, unless E2E_PLAYWRIGHT_SERVER names one
# already running, and removes it by name afterwards.
#
# Exit: the checker's verdict (0 PASS, 1 FAIL, 4 INVALID); 2 usage; 3 REFUSED.
# The quarantine selection never blocks on its tests' results, only on the
# list itself (a malformed line, a passed deadline, an entry matching no test).
set -uo pipefail

SEL="${1:-}"
case "$SEL" in
  journeys | quarantine | smoke | visual) ;;
  *) echo "usage: run-react-e2e-suite.sh <journeys|quarantine|smoke|visual> [<playwright arguments>...]" >&2; exit 2 ;;
esac
shift
PW_ARGS=("$@") # e.g. --shard=1/2; never --retries, --update-snapshots or a test file
for arg in ${PW_ARGS[@]+"${PW_ARGS[@]}"}; do
  case "$arg" in
    --retries* | --update-snapshots* | -u | --pass-with-no-tests | --last-failed | --only-changed* | --grep* | -g | --grep-invert* | -G | --project*)
      echo "REFUSED: $arg changes what the verdict means; the selection and the configuration decide it" >&2; exit 2 ;;
  esac
done
HERE="$(cd "$(dirname "$0")" && pwd -P)"
RESULTS="${E2E_RESULTS_DIR:-e2e-results}"
mkdir -p "$RESULTS" || { echo "ERROR: cannot create $RESULTS" >&2; exit 2; }
RESULTS="$(cd "$RESULTS" && pwd -P)"
export E2E_RESULTS_DIR="$RESULTS"
TARGET="$RESULTS/browser-target.json"

if [ -n "${E2E_RUN_ID:-}" ]; then
  python3 -I - "$TARGET" "${E2E_WEB_CONFIG:-e2e/web-config.txt}" << 'PY'
import json, os, re, subprocess, sys

target_file, web_config = sys.argv[1], sys.argv[2]
run_id = os.environ.get("E2E_RUN_ID", "")
kcfg = os.environ.get("E2E_KUBECONFIG", "")


def refuse(reason):
    print(f"REFUSED: {reason}", file=sys.stderr)
    sys.exit(3)


if not re.fullmatch(r"[a-z0-9][a-z0-9-]{0,39}", run_id):
    refuse(f"run id {run_id!r} is not one the environment script makes")
if not kcfg:
    refuse("E2E_KUBECONFIG is not set: start the suite through the environment script (make e2e)")
own = {os.path.realpath(os.path.expanduser("~/.kube/config"))}
own |= {os.path.realpath(p) for p in os.environ.get("KUBECONFIG", "").split(os.pathsep) if p}
if os.path.realpath(kcfg) in own:
    refuse("E2E_KUBECONFIG is the caller's own kubeconfig, not the run's")
context = f"kind-e2e-{run_id}"


def kubectl(*args, check=True):
    done = subprocess.run(["kubectl", "--kubeconfig", kcfg, "--context", context, *args],
                          capture_output=True, text=True, timeout=300)
    if check and done.returncode != 0:
        raise RuntimeError(done.stderr.strip() or f"kubectl {' '.join(args)} failed")
    return done.stdout


try:
    server = kubectl("config", "view", "--minify", "-o", "jsonpath={.clusters[0].cluster.server}").strip()
except RuntimeError:
    refuse(f"the run's kubeconfig has no context {context}")
if not re.fullmatch(r"https://127\.0\.0\.1:\d+", server):
    refuse(f"the API server {server!r} is not on this machine")
try:
    data = json.loads(kubectl("get", "configmap", "e2e-run-marker", "-n", "default", "-o", "json")).get("data") or {}
except RuntimeError:
    refuse("this cluster carries no run marker, so this run did not create it")
if data.get("run-id") != run_id:
    refuse(f"run marker says run {data.get('run-id')!r}, this run is {run_id!r}")
endpoints = {}
for key, value in data.items():
    if key.startswith("endpoint."):
        if not re.fullmatch(r"127\.0\.0\.1:\d{1,5}", value):
            refuse(f"endpoint {key} {value!r} is not a loopback address and port")
        endpoints[key[len("endpoint."):]] = value
web = os.environ.get("E2E_WEB_ENDPOINT", "web")
if web not in endpoints:
    refuse(f"the run marker has no endpoint {web!r} for the web shell")
with open(target_file, "w", encoding="utf-8") as out:
    json.dump({"mode": "run", "runId": run_id, "web": f"http://{endpoints[web]}",
               "endpoints": {k: f"http://{v}" for k, v in endpoints.items()}}, out, indent=2)

if not os.path.isfile(web_config):
    sys.exit(0)
changes = {}
for number, raw in enumerate(open(web_config, encoding="utf-8"), 1):
    line = raw.strip()
    if not line or line.startswith("#"):
        continue
    match = re.fullmatch(r"([a-z0-9][a-z0-9-]*)\|([A-Z_][A-Z0-9_]*)=(.*)", line)
    if not match:
        print(f"ERROR: {web_config}:{number}: needs <release>|<VARIABLE>=<value>", file=sys.stderr)
        sys.exit(2)
    release, name, value = match.groups()

    def address(m):
        if m.group(1) not in endpoints:
            print(f"ERROR: {web_config}:{number}: no endpoint {m.group(1)!r} in the run marker", file=sys.stderr)
            sys.exit(2)
        return endpoints[m.group(1)]

    changes.setdefault(release, []).append(f"{name}={re.sub(r'{([a-z0-9-]+)}', address, value)}")
for release, assignments in changes.items():
    found = kubectl("get", "deployments", "-A", "-l", f"app.kubernetes.io/instance={release}",
                    "-o", "jsonpath={range .items[*]}{.metadata.namespace}/{.metadata.name}{\"\\n\"}{end}").split()
    if not found:
        print(f"ERROR: no Deployment labelled app.kubernetes.io/instance={release}", file=sys.stderr)
        sys.exit(1)
    for item in found:
        namespace, name = item.split("/", 1)
        print(f"== configuring {namespace}/{name}: {' '.join(assignments)}")
        try:
            kubectl("set", "env", f"deployment/{name}", "-n", namespace, *assignments)
            kubectl("rollout", "status", f"deployment/{name}", "-n", namespace, "--timeout", "180s")
        except RuntimeError as exc:
            print(f"ERROR: {exc}", file=sys.stderr)
            sys.exit(1)
PY
  rc=$?
  [ "$rc" -eq 0 ] || exit "$rc"
elif [ "$SEL" = "smoke" ] && [ -n "${E2E_SMOKE_URL:-}" ]; then
  python3 -I - "$TARGET" "$E2E_SMOKE_URL" << 'PY'
import json, sys
from urllib.parse import urlsplit
url = urlsplit(sys.argv[2])
if url.scheme != "https" or not url.hostname:
    print(f"REFUSED: a deployed smoke target must be an https address, not {sys.argv[2]!r}", file=sys.stderr)
    sys.exit(3)
with open(sys.argv[1], "w", encoding="utf-8") as out:
    json.dump({"mode": "smoke", "runId": "", "web": f"https://{url.netloc}", "endpoints": {}}, out, indent=2)
PY
  rc=$?
  [ "$rc" -eq 0 ] || exit "$rc"
else
  echo "REFUSED: no run (E2E_RUN_ID) and no deployed smoke address (E2E_SMOKE_URL with the smoke selection): start the suite through make e2e" >&2
  exit 3
fi

SERVER=""
if [ "$SEL" = "visual" ] && [ -z "${E2E_PLAYWRIGHT_SERVER:-}" ]; then
  # Screenshots are rendered in Playwright's own container, pinned to the
  # package version; its browser reaches the run's addresses through this
  # machine (exposeNetwork in the configuration).
  VERSION="$(python3 -I -c 'import json; print(json.load(open("node_modules/@playwright/test/package.json"))["version"])' 2> /dev/null)"
  [ -n "$VERSION" ] || { echo "ERROR: @playwright/test is not installed (npm ci)" >&2; exit 2; }
  PORT="$(python3 -I -c 'import socket
s = socket.socket(); s.bind(("127.0.0.1", 0)); print(s.getsockname()[1]); s.close()')"
  SERVER="pw-e2e-${E2E_RUN_ID:-smoke}-$$"
  trap 'docker rm -f "$SERVER" > /dev/null 2>&1' EXIT
  echo "== starting mcr.microsoft.com/playwright:v$VERSION-noble as $SERVER"
  docker run -d --rm --name "$SERVER" -p "127.0.0.1:$PORT:3000" --init --ipc=host --user pwuser \
    "mcr.microsoft.com/playwright:v$VERSION-noble" \
    /bin/sh -c "cd /home/pwuser && npx -y playwright@$VERSION run-server --port 3000 --host 0.0.0.0" > /dev/null \
    || { echo "ERROR: could not start the pinned Playwright container" >&2; exit 1; }
  # Wait for the server inside the container, not for the published port: the
  # port accepts connections before anything listens behind it (seen).
  python3 -I - "$SERVER" << 'PY'
import subprocess, sys, time
deadline = time.monotonic() + 180
while time.monotonic() < deadline:
    logs = subprocess.run(["docker", "logs", sys.argv[1]], capture_output=True, text=True)
    if "Listening on" in logs.stdout + logs.stderr:
        sys.exit(0)
    time.sleep(1)  # poll interval inside a deadline
sys.exit("the pinned Playwright container did not start its server within 180s")
PY
  [ "$?" -eq 0 ] || exit 1
  export E2E_PLAYWRIGHT_SERVER="ws://127.0.0.1:$PORT/"
fi

REPORT="$RESULTS/playwright-$SEL.json"
rm -f "$REPORT"
rm -rf "$RESULTS/axe/$SEL"
echo "== playwright: $SEL${E2E_RELEASE_RUN:+ (release run)}"
E2E_SELECTION="$SEL" npx --no-install playwright test ${PW_ARGS[@]+"${PW_ARGS[@]}"}
pw=$?

set -- --report "$REPORT" --axe-dir "$RESULTS/axe/$SEL" --target "$TARGET" --selection "$SEL" \
  --quarantine e2e/quarantine.txt --exclusions e2e/axe-exclusions.txt
[ -z "${E2E_RUN_ID:-}" ] || set -- "$@" --run-id "$E2E_RUN_ID"
[ "${E2E_RELEASE_RUN:-}" != "1" ] || set -- "$@" --release
[ ! -f e2e/must-have.txt ] || set -- "$@" --must e2e/must-have.txt --features "${E2E_FEATURES_DIR:-features}"
"$HERE/check-react-e2e-run.sh" "$@" | tee "$RESULTS/verdict-$SEL.txt"
verdict=${PIPESTATUS[0]}

if [ "$verdict" -eq 0 ] && [ "$pw" -ne 0 ] && [ "$SEL" != "quarantine" ]; then
  echo "FAIL: playwright exited $pw although the checker found nothing; read the output above" >&2
  exit 1
fi
exit "$verdict"
