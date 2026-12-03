#!/bin/bash
# Synthetic-input test for python-performance-test's verdict script (decision
# D048, performance testing): fake per-round pytest-benchmark JSON in the shape
# pytest-benchmark 5.3.1 wrote in the skill's lab, and a fake interpreter
# (--python) that computes the two-sided Mann-Whitney U p-value in plain Python
# (exact without ties, normal approximation with ties) where the product's
# interpreter would use scipy. The scipy call itself was run in the skill's lab
# (examples/01). Needs no pytest-benchmark and no scipy.
set -uo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../lib/harness.sh"
# GitHub Actions sets these on every job; the tests set them only where a case needs them.
unset RUNNER_ENVIRONMENT RUNNER_NAME
SCRIPT="$REPO_ROOT/skills/python-performance-test/scripts/check-python-performance.sh"
TMP="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$TMP"' EXIT
FAILURES=0

# The fake interpreter: reads [[old, new], ...] on stdin, prints {"scipy", "results"}.
cat > "$TMP/fakepython" <<'EOF'
#!/bin/bash
exec python3 -I -c '
import json, math, sys
from functools import lru_cache
@lru_cache(maxsize=None)
def ways(n1, n2, u):
    if u < 0:
        return 0
    if n1 == 0 or n2 == 0:
        return 1 if u == 0 else 0
    return ways(n1 - 1, n2, u - n2) + ways(n1, n2 - 1, u)
res = []
for x, y in json.load(sys.stdin):
    n1, n2 = len(x), len(y)
    allv = sorted(x + y)
    if len(set(allv)) == 1:
        res.append([1.0, "all values equal: p = 1, as benchstat"]); continue
    ranks = {}
    i = 0
    while i < len(allv):
        j = i
        while j < len(allv) and allv[j] == allv[i]:
            j += 1
        ranks[allv[i]] = (i + 1 + j) / 2
        i = j
    u1 = sum(ranks[v] for v in x) - n1 * (n1 + 1) / 2
    us = min(u1, n1 * n2 - u1)
    if len(set(allv)) == len(allv):
        total = math.comb(n1 + n2, n1)
        p = min(1.0, 2 * sum(ways(n1, n2, k) for k in range(int(us) + 1)) / total)
        how = "exact"
    else:
        t = sum(c ** 3 - c for c in (allv.count(v) for v in set(allv)))
        n = n1 + n2
        sigma = math.sqrt(n1 * n2 * ((n + 1) - t / (n * (n - 1))) / 12)
        z = (abs(u1 - n1 * n2 / 2) - 0.5) / sigma
        p = min(1.0, math.erfc(z / math.sqrt(2)))
        how = "normal approximation, tie and continuity corrected"
    res.append([p, how])
print(json.dumps({"scipy": "fake-for-test", "results": res}))
'
EOF
chmod +x "$TMP/fakepython"
printf '#!/bin/bash\necho "ModuleNotFoundError: No module named %sscipy%s" >&2\nexit 1\n' "'" "'" > "$TMP/noscipy"
chmod +x "$TMP/noscipy"

# fixture <dir> <python that edits run, settings, base, slow, rounds_made, extra>
# Default: a complete pr-mode run of three benchmarks, 10 rounds a side, no change.
fixture() {
  python3 -I - "$1" "$2" <<'PY'
import json, os, sys
root, change = sys.argv[1:3]
out = os.path.join(root, "perf-out")
os.makedirs(out, exist_ok=True)
os.makedirs(os.path.join(root, "perf"), exist_ok=True)
OLD, NEW = "4fb27e1cb3360b0ab0741027785d61a2df2faaba", "ff2038e2a2c344124095017b6924796c32bfe2bb"
run = {"mode": "pr", "status": "complete", "old_ref": "v0.1.0", "old_commit": OLD, "new_commit": NEW,
       "rounds": "10", "python": "3.14.4", "uv": "uv 0.13.10", "machine": "Linux x86_64; test",
       "runner_environment": "github-hosted", "runner_name": "GitHub Actions 7"}
settings = ["# test settings", "rounds 10", "alpha 0.05", "release_runner perf-runner-01",
            "max_increase 10 default-unverified", "limit test_nearest 0.005 NFR-PERF-01",
            "memory_limit test_index 65536 NFR-MEM-01"]
base = {"test_nearest": 3.9e-4, "test_index": 1.2e-4, "test_label": 6.3e-8}
peak = {"test_index": 24928}
slow = {}          # benchmark -> factor on the new side
names = {"old": list(base), "new": list(base)}
rounds_made = {"old": 10, "new": 10}
shape = {}         # (side, benchmark) -> (rounds, iterations)
extra = {}
exec(change)
for side in ("old", "new"):
    for i in range(1, rounds_made[side] + 1):
        commit = OLD if side == "old" else NEW
        if extra.get("commit") and side == "new" and i == 3:
            commit = extra["commit"]
        benches = []
        for k, name in enumerate(names[side]):
            jitter = ((i * 7 + k * 3 + (5 if side == "new" else 0)) % 11) * 0.001 + (0.0005 if side == "new" else 0)
            fig = base.get(name, 1e-6) * (1 + jitter) * (slow.get(name, 1.0) if side == "new" else 1.0)
            r, it = shape.get((side, name), (20, 100))
            b = {"group": None, "name": name, "fullname": "tests/performance/test_x.py::" + name, "params": None,
                 "extra_info": {}, "options": {}, "stats": {"data": ([fig, fig, fig * 3] if (side, name) in extra.get("skew", ()) else [fig * 0.99, fig, fig * 1.01]), "rounds": r,
                 "iterations": it, "median": fig, "mean": fig}}
            if name in peak:
                b["extra_info"]["peak_bytes"] = peak[name] * (extra.get("peak_factor", 1) if side == "new" else 1)
            if not (extra.get("drop") == (side, i, name)):
                benches.append(b)
        if extra.get("dup") and side == "new" and i == 1:
            benches.append(dict(benches[0]))
        doc = {"machine_info": {"python_version": extra.get("pyver", "3.14.4") if (side == "old" and i == 1) else "3.14.4"},
               "commit_info": {"id": commit}, "benchmarks": benches, "datetime": "2026-11-29T00:00:00", "version": "5.3.1"}
        text = "" if extra.get("empty") == (side, i) else json.dumps(doc)
        open(os.path.join(out, f"{side}-{i:03d}.json"), "w").write(text)
if run is None:
    pass
else:
    open(os.path.join(out, "run.txt"), "w").write("".join(f"{k}={v}\n" for k, v in run.items()))
open(os.path.join(root, "perf", "settings.conf"), "w").write("\n".join(settings) + "\n")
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
  out="$(/bin/bash "$SCRIPT" --mode "$mode" --python "$TMP/fakepython" "$@" "$TMP/m" 2>&1)"
  code=$?
  if [ "$code" -eq "$want" ] && grep -E -- "$pattern" > /dev/null <<<"$out"; then
    echo "PASS: $name"
  else
    echo "FAIL: $name (exit $code, want $want; pattern '$pattern')"
    printf '%s\n' "$out" | sed 's/^/    /' | head -14
    FAILURES=$((FAILURES + 1))
  fi
}

REL='run["mode"] = "release"; run["runner_environment"] = "self-hosted"; run["runner_name"] = "perf-runner-01"'
SLOW='slow["test_nearest"] = 1.4'

case_ "unchanged code passes" 0 "Verdict: PASS" pr ''
case_ "unchanged rows are not significant" 0 "test_label .*~ .*no change \(not significant\)" pr ''
case_ "Bonferroni: alpha 0.05 over 3 benchmarks" 0 "alpha 0.05 / 3 benchmarks = 0.0166667 \(Bonferroni\)" pr ''
case_ "the exact test is used without ties" 0 "p computed: exact" pr ''
case_ "release: a real slowdown over the percentage fails and blocks" 1 "Verdict: FAIL \(the release is blocked" release "$REL; $SLOW"
case_ "release: the regression names benchmark, change and threshold" 1 "Problem: test_nearest \+40\.[0-9]+% \(p=1.08e-05\) over 10% \(default-unverified\)" release "$REL; $SLOW"
case_ "pull request: the same slowdown is reported, exit 0" 0 "Verdict: FAIL \(report only" pr "$SLOW"
case_ "a real slowdown within the percentage passes" 0 "real, within 10%" pr 'slow["test_label"] = 1.05'
case_ "the figure per round is the mean: one slow call in each new round counts" 1 "Problem: test_label \+6[67]\.[0-9]+%" release "$REL; extra['skew'] = [('new', 'test_label')]"
case_ "the verdict names the mean as the figure per round" 0 "Figure per round: the mean of that round's per-call times" pr ''
case_ "a faster benchmark passes" 0 "test_label .*faster" pr 'slow["test_label"] = 0.7'
case_ "a large change that is not significant is not a slowdown" 0 "test_index .*~ .*no change.*|Verdict: PASS" pr 'slow["test_index"] = 1.0'
case_ "a time limit exceeded fails" 1 "Problem: test_nearest time per call 6.0[0-9]* ms > 5 ms \(NFR-PERF-01\)" release "$REL; base['test_nearest'] = 6e-3"
case_ "a time limit met is reported" 0 "test_nearest time per call <= 5 ms \| NFR-PERF-01 .*met" pr ''
case_ "a peak-memory limit exceeded fails" 1 "Problem: test_index peak memory 249280 B > 65536 B \(NFR-MEM-01\)" release "$REL; extra['peak_factor'] = 10"
case_ "peak memory without a requirement is not gated" 0 "test_label peak memory \| none stated .*not gated" pr 'peak["test_label"] = 999999'
case_ "no memory requirement: memory is said to be not gated" 0 "Memory: not gated" pr 'settings = [s for s in settings if not s.startswith("memory_limit")]; peak.clear()'
case_ "a memory limit on a benchmark without peak_bytes is invalid" 2 "records no peak_bytes" pr 'peak.clear()'
case_ "a limit without a requirement id is refused" 2 "never an invented budget" pr 'settings.append("limit test_label 0.000001")'
case_ "a memory limit without a requirement id is refused" 2 "absolute memory limit needs the requirement id" pr 'settings.append("memory_limit test_label 1000 because")'
case_ "a limit on a benchmark that does not exist is invalid" 2 "does not measure" pr 'settings.append("limit test_gone 0.1 NFR-PERF-09")'
case_ "a threshold source that is not an id is refused" 2 "needs a requirement id or default-unverified" pr 'settings = [s if not s.startswith("max_increase") else "max_increase 10 because" for s in settings]'
case_ "no threshold is refused" 2 "max_increase <pct> <source> is required" pr 'settings = [s for s in settings if not s.startswith("max_increase")]'
case_ "fewer than 10 rounds in the settings is refused" 2 "at least 10" pr 'settings = [s if s != "rounds 10" else "rounds 5" for s in settings]; run["rounds"] = "5"'
case_ "a run whose rounds differ from the settings is invalid" 2 "the settings fix 10" pr 'run["rounds"] = "12"'
case_ "a missing round file is invalid" 2 "exactly 10 JSON files a side; missing \['new-010.json'\]" pr 'rounds_made["new"] = 9'
case_ "an extra round file is invalid" 2 "unexpected \['old-011.json'\]" pr 'rounds_made["old"] = 11'
case_ "an empty round file is invalid" 2 "old-004.json is empty" pr 'extra["empty"] = ("old", 4)'
case_ "a benchmark missing from one round is invalid" 2 "every benchmark needs a result in each of the 10 rounds: test_label \(9\)" pr 'extra["drop"] = ("new", 6, "test_label")'
case_ "a file from another commit is invalid" 2 "new-003.json was measured on commit deadbeef" pr 'extra["commit"] = "deadbeef"'
case_ "two benchmarks with one name are invalid" 2 "two benchmarks share a name" pr 'extra["dup"] = True'
case_ "rounds or iterations that differ (no pedantic) are invalid" 2 "rounds and iterations differ between runs .*benchmark.pedantic" pr 'shape[("new", "test_label")] = (162154, 100)'
case_ "two Python versions are invalid" 2 "different Python versions" pr 'extra["pyver"] = "3.13.9"'
case_ "missing run.txt is invalid" 2 "run.txt is missing" pr 'run = None'
case_ "an unfinished run is invalid" 2 "did not finish" pr 'run["status"] = "failed"'
case_ "an undeclared benchmark on one side is invalid" 2 "test_shelf_label \(new code only\), test_label \(old code only\)" pr 'names["new"] = ["test_nearest", "test_index", "test_shelf_label"]'
case_ "declared added and removed benchmarks are listed, not compared" 0 "added: renamed for the shelf printer" pr 'names["new"] = ["test_nearest", "test_index", "test_shelf_label"]; settings += ["added test_shelf_label | renamed for the shelf printer", "removed test_label | renamed for the shelf printer"]'
case_ "declared one-sided benchmarks leave the correction's count" 0 "alpha 0.05 / 2 benchmarks = 0.025" pr 'names["new"] = ["test_nearest", "test_index", "test_shelf_label"]; settings += ["added test_shelf_label | renamed", "removed test_label | renamed"]'
case_ "an added or removed line without a reason is refused" 2 "added needs a reason" pr 'settings.append("added test_x")'
case_ "a pr-mode run cannot be judged as a release" 2 "cannot be judged as release" release ''
case_ "release on a GitHub-hosted runner is invalid" 2 "dedicated self-hosted runner perf-runner-01" release 'run["mode"] = "release"'
case_ "release on a hosted runner that borrowed the name is invalid" 2 "this run was on github-hosted runner perf-runner-01" release "$REL; run['runner_environment'] = 'github-hosted'"
case_ "release on another self-hosted runner is invalid" 2 "self-hosted runner build-box" release "$REL; run['runner_name'] = 'build-box'"
case_ "release on the named self-hosted runner passes" 0 "Verdict: PASS" release "$REL"
case_ "an accepted slowdown against its old commit passes the release" 0 "ACCEPTED by the product owner 2026-11-29 \(up to 50%\)" release "$REL; $SLOW; settings.append('accept test_nearest 50 4fb27e1 2026-11-29 | true distances for the taste wheel')"
case_ "an accepted slowdown is listed with its reason" 0 "Accepted slowdown: test_nearest \+40.*true distances" release "$REL; $SLOW; settings.append('accept test_nearest 50 4fb27e1 2026-11-29 | true distances for the taste wheel')"
case_ "an accepted slowdown against another old commit still fails" 1 "REGRESSION" release "$REL; $SLOW; settings.append('accept test_nearest 50 abcdef1 2026-11-29 | true distances')"
case_ "an accepted slowdown larger than accepted still fails" 1 "REGRESSION" release "$REL; $SLOW; settings.append('accept test_nearest 20 4fb27e1 2026-11-29 | true distances')"
case_ "an accept line does not apply to a pull request" 0 "REGRESSION.*|Verdict: FAIL \(report only" pr "$SLOW; settings.append('accept test_nearest 50 4fb27e1 2026-11-29 | true distances')"
case_ "an accept line without a reason is refused" 2 "accept needs the product owner's reason" release "$REL; settings.append('accept test_nearest 50 4fb27e1 2026-11-29')"
case_ "first release: limits only" 0 "Verdict: PASS \(first release" release "$REL; run['old_commit'] = 'none'; rounds_made['old'] = 0"
case_ "first release: a limit exceeded fails" 1 "Verdict: FAIL \(first release" release "$REL; run['old_commit'] = 'none'; rounds_made['old'] = 0; base['test_nearest'] = 6e-3"
case_ "scipy missing is invalid" 2 "scipy's Mann-Whitney U test could not run.*No module named 'scipy'" pr '' --python "$TMP/noscipy"
case_ "an unknown argument is invalid" 2 "unknown or incomplete argument" pr '' --colour
case_ "an unknown mode is invalid" 2 "--mode must be pr or release" nightly ''

# The trend file: a header once, one line per compared benchmark, appended.
rm -rf "$TMP/m"; mkdir -p "$TMP/m"; fixture "$TMP/m" ''
/bin/bash "$SCRIPT" --mode pr --python "$TMP/fakepython" --trend "$TMP/m/trend.csv" "$TMP/m" > /dev/null 2>&1
/bin/bash "$SCRIPT" --mode pr --python "$TMP/fakepython" --trend "$TMP/m/trend.csv" "$TMP/m" > /dev/null 2>&1
lines="$(wc -l < "$TMP/m/trend.csv" | tr -d ' ')"
headers="$(grep -c '^date,mode,' "$TMP/m/trend.csv")"
if [ "$lines" -eq 7 ] && [ "$headers" -eq 1 ]; then echo "PASS: trend lines appended under one header"; else echo "FAIL: trend file has $lines lines and $headers headers"; FAILURES=$((FAILURES + 1)); fi
if grep -F "Verdict: PASS" "$TMP/m/perf-out/verdict.txt" > /dev/null; then echo "PASS: verdict.txt written"; else echo "FAIL: verdict.txt missing"; FAILURES=$((FAILURES + 1)); fi
# Without --python the project's own .venv/bin/python is used.
mkdir -p "$TMP/m/.venv/bin"; cp "$TMP/fakepython" "$TMP/m/.venv/bin/python"
if /bin/bash "$SCRIPT" --mode pr "$TMP/m" 2>&1 | grep -F "scipy fake-for-test" > /dev/null; then echo "PASS: the project's .venv interpreter computes the test by default"; else echo "FAIL: .venv interpreter not used"; FAILURES=$((FAILURES + 1)); fi

[ "$FAILURES" -eq 0 ] && echo "All check-python-performance tests passed." || echo "$FAILURES check-python-performance test(s) failed."
exit "$FAILURES"
