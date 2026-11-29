#!/bin/bash
# Synthetic-input test for go-performance-test's verdict script (decision D048,
# performance testing): fake runner output and a fake benchstat that prints CSV
# in the shape the pinned benchstat printed in the skill's lab. Needs no Go and
# no benchstat.
set -uo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../lib/harness.sh"
# GitHub Actions sets these on every job; the tests set them only where a case needs them.
unset RUNNER_ENVIRONMENT RUNNER_NAME
SCRIPT="$REPO_ROOT/skills/go-performance-test/scripts/check-go-performance.sh"
TMP="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$TMP"' EXIT
FAILURES=0

# fixture <dir> <python that edits run, rows, settings, old_n, new_n, extra>
# Default: a complete pr-mode run of three benchmarks, 10 rounds, all "~".
fixture() {
  python3 -I - "$1" "$2" <<'PY'
import os, sys
root, change = sys.argv[1:3]
out = os.path.join(root, "perf-out")
os.makedirs(out, exist_ok=True)
os.makedirs(os.path.join(root, "perf"), exist_ok=True)
run = {"mode": "pr", "status": "complete", "old_ref": "v0.1.0",
       "old_commit": "e5979b6e39254823a9e07f207040c0167c578171",
       "new_commit": "1a2fa65ff1126b9a1e7114bb46cf228ef6c699d8", "rounds": "10", "go": "go1.27.4",
       "machine": "Linux x86_64; cpu: test", "runner_environment": "github-hosted", "runner_name": "GitHub Actions 7"}
settings = ["# test settings", "bench .", "packages ./...", "rounds 10", "alpha 0.05", "release_runner perf-runner-01",
            "max_increase sec/op 10 default-unverified", "max_increase allocs/op 0 NFR-PERF-02",
            "limit Nearest sec/op 0.00005 NFR-PERF-01"]
# rows[unit] = list of (name, old, new, delta, p)
rows = {
    "sec/op": [("Nearest-10", "2.1e-06", "2.11e-06", "~", "p=0.618 n=10"),
               ("ParseRecipe-10", "9.2e-08", "9.1e-08", "~", "p=0.481 n=10"),
               ("Label-10", "2.0e-08", "2.0e-08", "~", "p=0.617 n=10")],
    "B/op": [("Nearest-10", "0", "0", "~", "p=1.000 n=10"), ("ParseRecipe-10", "160", "160", "~", "p=1.000 n=10"),
             ("Label-10", "35", "35", "~", "p=1.000 n=10")],
    "allocs/op": [("Nearest-10", "0", "0", "~", "p=1.000 n=10"), ("ParseRecipe-10", "2", "2", "~", "p=1.000 n=10"),
                  ("Label-10", "2", "2", "~", "p=1.000 n=10")],
}
old_n = {"Nearest": 10, "ParseRecipe": 10, "Label": 10}
new_n = dict(old_n)
stderr = ["F14: all samples are equal", "B17: summaries must be >0 to compute geomean"]
extra = {}
exec(change)
def bench_file(counts):
    text = "goos: linux\ngoarch: amd64\npkg: example.com/dyelot/internal/dyelot\ncpu: test\n"
    for i in range(max(counts.values() or [0])):
        for name, n in counts.items():
            if i < n:
                text += f"Benchmark{name}-10   \t  578370\t      2037 ns/op\t       0 B/op\t       0 allocs/op\n"
    return text + "PASS\n"
open(os.path.join(out, "run.txt"), "w").write("".join(f"{k}={v}\n" for k, v in run.items()) if run is not None else "")
if run is None:
    os.remove(os.path.join(out, "run.txt"))
if extra.get("old") != "absent":
    open(os.path.join(out, "old.txt"), "w").write("" if extra.get("old") == "empty" else bench_file(old_n))
if extra.get("new") != "absent":
    open(os.path.join(out, "new.txt"), "w").write(bench_file(new_n))
open(os.path.join(root, "perf", "settings.conf"), "w").write("\n".join(settings) + "\n")
single = run is not None and run.get("old_commit") == "none"
csv = "goos: linux\ngoarch: amd64\npkg: example.com/dyelot/internal/dyelot\ncpu: test\n"
for unit, rs in rows.items():
    if single:
        csv += ",new.txt,\n" + f",{unit},CI\n"
        csv += "".join(f"{n},{new},1%\n" for n, old, new, d, p in rs)
    else:
        csv += ",old.txt,,new.txt,,,\n" + f",{unit},CI,{unit},CI,vs base,P\n"
        csv += "".join(f"{n},{old},1%,{new},2%,{d},{p}\n" for n, old, new, d, p in rs)
    csv += "geomean,1e-07,,1e-07,,+0.00%,\n\n"
open(os.path.join(root, "bench.csv"), "w").write(csv)
open(os.path.join(root, "bench.err"), "w").write("".join(l + "\n" for l in stderr))
fake = os.path.join(root, "benchstat")
open(fake, "w").write("#!/bin/bash\nprintf '%s\\n' \"$*\" > \"" + root + "/args.txt\"\ncat \"" + root
                      + "/bench.csv\"\ncat \"" + root + "/bench.err\" >&2\nexit 0\n")
os.chmod(fake, 0o755)
PY
}

# case_ <name> <expected exit> <regex> <mode> <fixture change> [extra arguments]
case_() {
  local name="$1" want="$2" pattern="$3" mode="$4" change="$5"
  shift 5
  rm -rf "$TMP/m"
  mkdir -p "$TMP/m"
  fixture "$TMP/m" "$change"
  local out code
  out="$(/bin/bash "$SCRIPT" --mode "$mode" --benchstat "$TMP/m/benchstat" "$@" "$TMP/m" 2>&1)"
  code=$?
  if [ "$code" -eq "$want" ] && grep -E "$pattern" > /dev/null <<<"$out"; then
    echo "PASS: $name"
  else
    echo "FAIL: $name (exit $code, want $want; pattern '$pattern')"
    printf '%s\n' "$out" | sed 's/^/    /' | head -14
    FAILURES=$((FAILURES + 1))
  fi
}

REL='run["mode"] = "release"; run["runner_environment"] = "self-hosted"; run["runner_name"] = "perf-runner-01"'
SLOW='rows["sec/op"][0] = ("Nearest-10", "2.1e-06", "3.0e-06", "+42.86%", "p=0.000 n=10")'

case_ "unchanged code passes" 0 "Verdict: PASS" pr ''
case_ "benign benchstat notes (all samples equal, geomean) do not invalidate" 0 "Verdict: PASS" pr ''
case_ "Bonferroni: alpha 0.05 over 3 benchmarks x 2 metrics" 0 "0.05 / 6 comparisons = 0.00833333" pr ''
if grep -E -- "-format csv -alpha 0.008333" "$TMP/m/args.txt" > /dev/null; then echo "PASS: benchstat is given the corrected alpha"; else echo "FAIL: benchstat alpha not corrected: $(cat "$TMP/m/args.txt")"; FAILURES=$((FAILURES + 1)); fi
case_ "release: a real slowdown over the percentage fails and blocks" 1 "REGRESSION.*Verdict: FAIL|Verdict: FAIL" release "$REL; $SLOW"
case_ "release: the regression names benchmark, change and threshold" 1 "Problem: Nearest sec/op \+42.86%.*over 10%" release "$REL; $SLOW"
case_ "pull request: the same slowdown is reported, exit 0" 0 "Verdict: FAIL \(report only" pr "$SLOW"
case_ "a real slowdown within the percentage passes" 0 "real, within 10%.*|Verdict: PASS" pr 'rows["sec/op"][1] = ("ParseRecipe-10", "9.2e-08", "1.0e-07", "+8.76%", "p=0.000 n=10")'
case_ "a large change benchstat marks ~ is not a slowdown" 0 "Verdict: PASS" pr 'rows["sec/op"][2] = ("Label-10", "2.0e-08", "2.6e-08", "~", "p=0.089 n=10")'
case_ "a faster benchmark passes" 0 "faster" pr 'rows["sec/op"][2] = ("Label-10", "2.0e-08", "1.0e-08", "-50.00%", "p=0.000 n=10")'
case_ "an allocation increase fails at 0%" 1 "Label allocs/op \+50.00%" release "$REL; rows['allocs/op'][2] = ('Label-10', '2', '3', '+50.00%', 'p=0.000 n=10')"
case_ "B/op is not judged without a threshold" 0 "Verdict: PASS" pr "rows['B/op'][2] = ('Label-10', '35', '64', '+82.86%', 'p=0.000 n=10')"
case_ "an absolute limit exceeded fails" 1 "EXCEEDED.*|Problem: Nearest sec/op 60 µs > 50 µs \(NFR-PERF-01\)" release "$REL; rows['sec/op'][0] = ('Nearest-10', '5.9e-05', '6.0e-05', '~', 'p=0.400 n=10')"
case_ "a limit without a requirement id is refused" 2 "never an invented budget" pr 'settings.append("limit Label sec/op 0.000005")'
case_ "a threshold source that is not an id is refused" 2 "needs a requirement id or default-unverified" pr 'settings.append("max_increase B/op 5 because")'
case_ "no sec/op threshold is refused" 2 "max_increase sec/op" pr 'settings = [s for s in settings if not s.startswith("max_increase sec/op")]'
case_ "fewer than 10 rounds in the settings is refused" 2 "at least 10" pr 'settings = [s if s != "rounds 10" else "rounds 5" for s in settings]; run["rounds"] = "5"'
case_ "a run whose rounds differ from the settings is invalid" 2 "the settings fix 10" pr 'run["rounds"] = "12"'
case_ "missing run.txt is invalid" 2 "run.txt is missing" pr 'run = None'
case_ "an unfinished run is invalid" 2 "did not finish" pr 'run["status"] = "failed"'
case_ "missing new.txt is invalid" 2 "new.txt is missing" pr 'extra["new"] = "absent"'
case_ "empty old.txt is invalid" 2 "old.txt is empty" pr 'extra["old"] = "empty"'
case_ "a benchmark with fewer results than rounds is invalid" 2 "must equal the fixed 10 rounds: Label \(9\)" pr 'new_n["Label"] = 9'
case_ "benchstat n below the fixed count is invalid" 2 "benchstat used p=0.300 n=9\+10" pr 'rows["sec/op"][1] = ("ParseRecipe-10", "9.2e-08", "9.1e-08", "~", "p=0.300 n=9+10")'
case_ "an undeclared benchmark on one side is invalid" 2 "ShelfLabel \(new code only\).*Label \(old code only\)|not declared" pr 'new_n = {"Nearest": 10, "ParseRecipe": 10, "ShelfLabel": 10}'
case_ "declared added and removed benchmarks are listed, not compared" 0 "added: renamed for the shelf printer" pr 'new_n = {"Nearest": 10, "ParseRecipe": 10, "ShelfLabel": 10}; settings += ["added ShelfLabel | renamed for the shelf printer", "removed Label | renamed for the shelf printer"]; rows = {u: [r for r in rs if not r[0].startswith("Label")] for u, rs in rows.items()}'
if [ -f "$TMP/m/perf-out/new.common.txt" ] && ! grep -F "BenchmarkShelfLabel" "$TMP/m/perf-out/new.common.txt" > /dev/null && grep -F "BenchmarkNearest" "$TMP/m/perf-out/new.common.txt" > /dev/null; then echo "PASS: one-sided benchmarks are left out of benchstat's input"; else echo "FAIL: new.common.txt missing or wrong"; FAILURES=$((FAILURES + 1)); fi
case_ "another benchstat warning is invalid" 2 "benchstat warned: B4: need >= 6 samples" pr 'stderr.append("B4: need >= 6 samples for confidence interval at level 0.95")'
case_ "a pr-mode run cannot be judged as a release" 2 "cannot be judged as release" release ''
case_ "release on a GitHub-hosted runner is invalid" 2 "dedicated self-hosted runner perf-runner-01" release 'run["mode"] = "release"'
case_ "release on a hosted runner that borrowed the name is invalid" 2 "this run was on github-hosted runner perf-runner-01" release "$REL; run['runner_environment'] = 'github-hosted'"
case_ "release on another self-hosted runner is invalid" 2 "self-hosted runner build-box" release "$REL; run['runner_name'] = 'build-box'"
case_ "release on the named self-hosted runner passes" 0 "Verdict: PASS" release "$REL"
case_ "an accepted slowdown against its old commit passes the release" 0 "ACCEPTED by the product owner 2026-11-29.*|Accepted slowdown" release "$REL; $SLOW; settings.append('accept Nearest sec/op 50 e5979b6 2026-11-29 | true distances for the colour report')"
case_ "an accepted slowdown against another old commit still fails" 1 "REGRESSION" release "$REL; $SLOW; settings.append('accept Nearest sec/op 50 abcdef1 2026-11-29 | true distances for the colour report')"
case_ "an accepted slowdown larger than accepted still fails" 1 "REGRESSION" release "$REL; $SLOW; settings.append('accept Nearest sec/op 20 e5979b6 2026-11-29 | true distances for the colour report')"
case_ "an accept line without a reason is refused" 2 "accept needs the product owner's reason" release "$REL; settings.append('accept Nearest sec/op 50 e5979b6 2026-11-29')"
case_ "first release: limits only" 0 "first release" release "$REL; run['old_commit'] = 'none'; extra['old'] = 'absent'"
case_ "first release: a limit exceeded fails" 1 "Verdict: FAIL \(first release" release "$REL; run['old_commit'] = 'none'; extra['old'] = 'absent'; rows['sec/op'][0] = ('Nearest-10', '0', '6.0e-05', '', '')"
case_ "an unknown argument is invalid" 2 "unknown or incomplete argument" pr '' --colour

# The trend file: a header once, one line per compared row, appended.
rm -rf "$TMP/m"; mkdir -p "$TMP/m"; fixture "$TMP/m" ''
/bin/bash "$SCRIPT" --mode pr --benchstat "$TMP/m/benchstat" --trend "$TMP/m/trend.csv" "$TMP/m" > /dev/null 2>&1
/bin/bash "$SCRIPT" --mode pr --benchstat "$TMP/m/benchstat" --trend "$TMP/m/trend.csv" "$TMP/m" > /dev/null 2>&1
lines="$(wc -l < "$TMP/m/trend.csv" | tr -d ' ')"
headers="$(grep -c '^date,mode,' "$TMP/m/trend.csv")"
if [ "$lines" -eq 13 ] && [ "$headers" -eq 1 ]; then echo "PASS: trend lines appended under one header"; else echo "FAIL: trend file has $lines lines and $headers headers"; FAILURES=$((FAILURES + 1)); fi
if grep -F "Verdict: PASS" "$TMP/m/perf-out/verdict.txt" > /dev/null; then echo "PASS: verdict.txt written"; else echo "FAIL: verdict.txt missing"; FAILURES=$((FAILURES + 1)); fi

[ "$FAILURES" -eq 0 ] && echo "All check-go-performance tests passed." || echo "$FAILURES check-go-performance test(s) failed."
exit "$FAILURES"
