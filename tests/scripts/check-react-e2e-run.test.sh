#!/bin/bash
# Synthetic-input test for react-e2e-testing's check-react-e2e-run.sh: fake
# Playwright JSON reports, axe results, target files and lists. Needs no Node,
# browser or cluster. Each case breaks one thing and expects its rule.
set -uo pipefail
unset RUNNER_ENVIRONMENT RUNNER_NAME
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../lib/harness.sh"
SCRIPT="$REPO_ROOT/skills/react-e2e-testing/scripts/check-react-e2e-run.sh"
TMP="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$TMP"' EXIT
FAILURES=0

# make <dir> <spec of the report as Python literals>
# Builds report.json, target.json, axe/*.json, features/, must.txt, quarantine.txt, exclusions.txt.
make() {
  local dir="$TMP/$1"
  rm -rf "$dir"; mkdir -p "$dir/axe" "$dir/features"
  python3 -I - "$dir" "$2" <<'PY'
import json, os, sys
d, spec = sys.argv[1], sys.argv[2]
env = {"tests": [("chromium", "AC-US-1.1 borrow a puzzle", "expected", [0])],
       "browsers_axe": ["chromium"], "web": "http://127.0.0.1:50001", "run": "lab-1",
       "meta_url": None, "meta_run": None, "errors": [], "violations": [], "incomplete": [],
       "target_size": True, "tags": ["wcag2a", "wcag2aa", "wcag21a", "wcag21aa", "wcag22aa"],
       "quarantine": [], "exclusions": [], "mode": "run", "trace": True, "features": "@AC-US-1.1\n@AC-US-3.1\n"}
exec(spec, {}, env)
specs = []
for project, title, status, retries in env["tests"]:
    results = []
    for i, r in enumerate(retries):
        rs = {0: "failed", 1: "passed"}[r] if status == "flaky" else {"expected": "passed", "unexpected": "failed", "skipped": "skipped"}[status]
        ann = [{"type": "trace-id", "description": f"{i:032x}"}] if env["trace"] else []
        results.append({"retry": i, "status": rs, "annotations": ann})
    specs.append({"title": title, "file": "journeys/x.spec.ts", "tags": [],
                  "tests": [{"projectName": project, "status": status, "annotations": [], "results": results}]})
specs.append({"title": "sign in once", "file": "auth.setup.ts", "tags": [],
              "tests": [{"projectName": "setup", "status": "expected", "annotations": [], "results": [{"retry": 0, "status": "passed"}]}]})
report = {"config": {"metadata": {"runId": env["meta_run"] or env["run"], "baseURL": env["meta_url"] or env["web"]}},
          "suites": [{"title": "x.spec.ts", "file": "x.spec.ts", "specs": specs}], "errors": env["errors"], "stats": {}}
json.dump(report, open(os.path.join(d, "report.json"), "w"))
json.dump({"mode": env["mode"], "runId": env["run"] if env["mode"] == "run" else "", "web": env["web"], "endpoints": {}},
          open(os.path.join(d, "target.json"), "w"))
for b in env["browsers_axe"]:
    json.dump({"checkpoint": "c", "project": b, "test": "t", "tags": env["tags"], "targetSizeRan": env["target_size"],
               "colorContrastRan": True, "violations": env["violations"], "incomplete": env["incomplete"]},
              open(os.path.join(d, "axe", f"{b}.json"), "w"))
open(os.path.join(d, "features", "a.feature"), "w").write("Feature: f\n" + env["features"])
open(os.path.join(d, "must.txt"), "w").write("# must\nUS-1\n")
open(os.path.join(d, "quarantine.txt"), "w").write("# q\n" + "".join(l + "\n" for l in env["quarantine"]))
open(os.path.join(d, "exclusions.txt"), "w").write("# x\n" + "".join(l + "\n" for l in env["exclusions"]))
PY
}

# check <case> <expected exit> <expected text or -> [extra args...]
check() {
  local name="$1" want="$2" text="$3"; shift 3
  local d="$TMP/$name" out rc
  out="$(bash "$SCRIPT" --report "$d/report.json" --target "$d/target.json" --axe-dir "$d/axe" --run-id lab-1 \
    --quarantine "$d/quarantine.txt" --exclusions "$d/exclusions.txt" --must "$d/must.txt" --features "$d/features" \
    --today 2026-11-30 "$@" 2>&1)"
  rc=$?
  if [ "$rc" -ne "$want" ]; then
    echo "FAIL: $name: exit $rc, wanted $want"; echo "$out" | sed 's/^/    /'; FAILURES=$((FAILURES + 1)); return
  fi
  if [ "$text" != "-" ] && ! grep -F -- "$text" > /dev/null <<< "$out"; then
    echo "FAIL: $name: output lacks '$text'"; echo "$out" | sed 's/^/    /'; FAILURES=$((FAILURES + 1)); return
  fi
  echo "PASS: $name"
}

make pass ''
check pass 0 "VERDICT: PASS" --selection journeys

make failed 'tests=[("chromium","AC-US-1.1 borrow a puzzle","unexpected",[0,0])]'
check failed 1 "FAIL FAILED [chromium] AC-US-1.1" --selection journeys

make flaky 'tests=[("chromium","AC-US-1.1 borrow a puzzle","expected",[0]),("chromium","AC-US-1.2 page","flaky",[0,1])]'
check flaky 1 "FAIL FLAKY [chromium] AC-US-1.2 page passed only on its retry" --selection journeys

make flaky-in-quarantine-run 'tests=[("chromium","AC-US-1.2 page","flaky",[0,1])]; quarantine=["AC-US-1.2 page | https://x.invalid/1 | 2026-12-14"]'
check flaky-in-quarantine-run 0 "QUARANTINED-FLAKY" --selection quarantine

make expired 'quarantine=["AC-US-1.2 page | https://x.invalid/1 | 2026-11-29"]'
check expired 1 "FAIL EXPIRED" --selection journeys

make malformed-quarantine 'quarantine=["AC-US-1.2 page | no issue"]'
check malformed-quarantine 1 "FAIL QUARANTINE" --selection journeys

make stale 'tests=[("chromium","AC-US-1.2 page","expected",[0])]; quarantine=["AC-US-1.2 page | https://x.invalid/1 | 2026-12-14","AC-US-1.9 gone | https://x.invalid/2 | 2026-12-14"]'
check stale 1 "FAIL STALE" --selection quarantine

make skipped 'tests=[("chromium","AC-US-1.1 borrow a puzzle","expected",[0]),("chromium","AC-US-1.2 page","skipped",[0])]'
check skipped 1 "FAIL SKIP" --selection journeys

make only 'errors=[{"message":"Error: item focused with .only is not allowed due to the forbidOnly option"}]'
check only 1 "test.only or describe.only" --selection journeys

make notrace 'tests=[("chromium","AC-US-1.1 borrow a puzzle","unexpected",[0,0])]; trace=False'
check notrace 1 "FAIL NOTRACE" --selection journeys

make wrong-target 'meta_url="https://staging.example.invalid"'
check wrong-target 1 "FAIL TARGET" --selection journeys

make other-run 'meta_run="someone-else"'
check other-run 1 "FAIL TARGET" --selection journeys

make deployed-journeys 'mode="smoke"; web="https://shop.example.invalid"'
check deployed-journeys 1 "only smoke may address one" --selection journeys

make release-missing 'tests=[("chromium","AC-US-1.1 borrow a puzzle","expected",[0]),("firefox","AC-US-1.1 borrow a puzzle","expected",[0])]; browsers_axe=["chromium","firefox"]'
check release-missing 1 "FAIL BROWSER webkit did not run" --selection journeys --release

make release-all 'tests=[(b,"AC-US-1.1 borrow a puzzle","expected",[0]) for b in ("chromium","firefox","webkit")]; browsers_axe=["chromium","firefox","webkit"]'
check release-all 0 "VERDICT: PASS" --selection journeys --release

make violation 'violations=[{"id":"color-contrast","nodes":[{"target":["p"]}]}]'
check violation 1 "FAIL AXE" --selection journeys

make excluded 'violations=[{"id":"color-contrast","nodes":[{"target":["p"]}]}]; exclusions=["color-contrast | [\"p\"] | vendor widget, replaced in Q1 | product owner, 2026-11-30"]'
check excluded 0 "EXCLUDED" --selection journeys

make bad-exclusion 'exclusions=["color-contrast | [\"p\"] | no approval"]'
check bad-exclusion 1 "FAIL EXCLUSION" --selection journeys

make no-target-size 'target_size=False'
check no-target-size 1 "FAIL TARGETSIZE" --selection journeys

make missing-tag 'tags=["wcag2a","wcag2aa"]'
check missing-tag 1 "wcag22aa" --selection journeys

make incomplete 'incomplete=[{"id":"color-contrast","nodes":[{"target":["h1"]}]}]'
check incomplete 0 "NEEDS-REVIEW" --selection journeys

make no-scan 'browsers_axe=[]'
check no-scan 1 "FAIL NOAXE" --selection journeys

make uncovered 'features="@AC-US-1.1\n@AC-US-1.2\n"'
check uncovered 1 "FAIL UNCOVERED Must Have criterion AC-US-1.2" --selection journeys

make not-must 'features="@AC-US-1.1\n@AC-US-3.1\n"'
check not-must 0 "VERDICT: PASS" --selection journeys

make nothing-ran 'tests=[]'
check nothing-ran 4 "INVALID" --selection journeys

mkdir -p "$TMP/no-report"
check no-report 4 "INVALID no Playwright report" --selection journeys

check usage 2 "usage" --selection sometimes

if [ "$FAILURES" -eq 0 ]; then echo "PASS: check-react-e2e-run.sh (all cases)"; exit 0; fi
echo "FAIL: check-react-e2e-run.sh ($FAILURES cases)"; exit 1
