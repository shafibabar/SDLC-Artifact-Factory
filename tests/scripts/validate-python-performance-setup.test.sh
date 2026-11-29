#!/bin/bash
# Synthetic-input test for python-performance-test's setup validator. The good
# product is assembled from the skill's own templates and its lean example
# (pyproject.toml, benchmark file, settings, Makefile lines, workflows), so the
# shipped files are proven to pass; each case then breaks one rule. uv.lock is
# a minimal stand-in holding the pinned versions. Needs no uv, no
# pytest-benchmark and no scipy.
set -uo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../lib/harness.sh"
# GitHub Actions sets these on every job; the tests set them only where a case needs them.
unset RUNNER_ENVIRONMENT RUNNER_NAME
SKILL="$REPO_ROOT/skills/python-performance-test"
SCRIPT="$SKILL/scripts/validate-python-performance-setup.sh"
TMP="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$TMP"' EXIT
FAILURES=0

# good <dir>: a product built from the shipped code blocks.
good() {
  python3 -I - "$SKILL" "$1" <<'PY'
import os, re, shutil, sys
skill, root = sys.argv[1:3]
order = ["templates/project-settings.md", "templates/benchmark-file.md", "templates/settings.md",
         "templates/make-targets.md", "templates/workflows.md", "examples/01-lean-tea-blend-counter.md"]
pat = re.compile(r"^### `([^`]+)`[^\n]*\n\n```[a-z]*\n(.*?)^```", re.M | re.S)
for rel in order:
    for path, body in pat.findall(open(os.path.join(skill, rel), encoding="utf-8").read()):
        target = os.path.join(root, path)
        os.makedirs(os.path.dirname(target), exist_ok=True)
        open(target, "w", encoding="utf-8").write(body)
for d in ("tests", "tests/unit", "tests/performance"):
    open(os.path.join(root, d, "__init__.py"), "w").close()
os.makedirs(os.path.join(root, "scripts"), exist_ok=True)
for s in ("run-python-performance.sh", "check-python-performance.sh"):
    shutil.copy(os.path.join(skill, "scripts", s), os.path.join(root, "scripts", s))
lock = "version = 1\n"
for name, version in (("pytest", "9.2.0"), ("pytest-asyncio", "1.5.0"), ("pytest-benchmark", "5.3.1"), ("scipy", "1.18.1")):
    lock += f'\n[[package]]\nname = "{name}"\nversion = "{version}"\nsource = {{ registry = "https://pypi.org/simple" }}\n'
open(os.path.join(root, "uv.lock"), "w").write(lock)
PY
}

# edit <dir> <file> <python statement on t>
edit() {
  python3 -I - "$1/$2" "$3" <<'PY'
import os, sys
path, stmt = sys.argv[1:3]
os.makedirs(os.path.dirname(path), exist_ok=True)
try:
    t = open(path, encoding="utf-8").read()
except OSError:
    t = ""
exec(stmt)
open(path, "w", encoding="utf-8").write(t)
PY
}

# case_ <name> <expected exit> <regex> <file> <python statement on t>
case_() {
  local name="$1" want="$2" pattern="$3" file="$4" stmt="$5"
  rm -rf "$TMP/p"; mkdir -p "$TMP/p"; good "$TMP/p"
  [ -n "$file" ] && edit "$TMP/p" "$file" "$stmt"
  local out code
  out="$(/bin/bash "$SCRIPT" "$TMP/p" 2>&1)"; code=$?
  if [ "$code" -eq "$want" ] && grep -E -- "$pattern" > /dev/null <<<"$out"; then
    echo "PASS: $name"
  else
    echo "FAIL: $name (exit $code, want $want; pattern '$pattern')"
    printf '%s\n' "$out" | sed 's/^/    /' | head -12
    FAILURES=$((FAILURES + 1))
  fi
}

B=tests/performance/test_blends_performance.py
case_ "the shipped templates and example pass" 0 "^0 FAIL, 3 WARN$" "" ""
case_ "the default percentage is a warning" 0 "WARN: perf/settings.conf:[0-9]+: the percentage is the skill's default, unverified" "" ""
case_ "a requirement id missing from artifacts/ is a warning" 0 "WARN: .*NFR-MEM-01 not found under artifacts/" "" ""
case_ "the ids found under artifacts/ clear the warning" 0 "^0 FAIL, 1 WARN$" "artifacts/teablend/design/nfr.md" 't = "NFR-PERF-01 and NFR-MEM-01\n"'
case_ "no settings file fails" 1 "perf/settings.conf: missing" "perf/settings.conf" 'import os; os.remove(path); raise SystemExit'
case_ "fewer than 10 rounds fails" 1 "rounds must be fixed in advance, at least 10" "perf/settings.conf" 't = t.replace("rounds         10", "rounds         5")'
case_ "no percentage fails" 1 "no max_increase line" "perf/settings.conf" 't = t.replace("max_increase   10  default-unverified", "")'
case_ "a percentage without a source id fails" 1 "the percentage needs the requirement id" "perf/settings.conf" 't = t.replace("10  default-unverified", "10  team-feeling")'
case_ "a limit without a requirement id fails" 1 "limit needs the requirement id" "perf/settings.conf" 't += "limit test_label 0.000001\n"'
case_ "a memory limit without a requirement id fails" 1 "memory_limit needs the requirement id" "perf/settings.conf" 't += "memory_limit test_label 4096 guess\n"'
case_ "no release runner fails" 1 "no release_runner" "perf/settings.conf" 't = t.replace("release_runner perf-runner-01", "")'
case_ "an accept line without a reason fails" 1 "accept needs a reason" "perf/settings.conf" 't += "accept test_label 20 abc1234 2026-11-29\n"'
case_ "a loose pytest-benchmark pin fails" 1 "pytest-benchmark must be pinned to an exact version" "pyproject.toml" 't = t.replace("pytest-benchmark==5.3.1", "pytest-benchmark>=4.0")'
case_ "an unpinned scipy fails" 1 "scipy must be pinned to an exact version.*absent|scipy must be pinned" "pyproject.toml" 't = t.replace("    \"scipy==1.18.1\",\n", "")'
case_ "a loose pytest pin fails" 1 "pytest must be pinned to an exact version" "pyproject.toml" 't = t.replace("\"pytest==9.2.0\"", "\"pytest>=8.0\"")'
case_ "a lock file with another version fails" 1 "scipy is 1.17.0 in the lock file, 1.18.1 in pyproject.toml" "uv.lock" 't = t.replace("1.18.1", "1.17.0")'
case_ "no lock file fails" 1 "uv.lock: missing" "uv.lock" 'import os; os.remove(path); raise SystemExit'
case_ "an unregistered performance marker fails" 1 "performance marker is not registered" "pyproject.toml" 't = t.replace("\"performance: ", "\"perf: ")'
case_ "strict markers off is a warning" 0 "strict markers are off" "pyproject.toml" 't = t.replace("strict = true\n", "")'
case_ "a tests/benchmarks folder fails" 1 "tests/benchmarks: benchmarks live in tests/performance/" "tests/benchmarks/test_x_bench.py" 't = "def test_x():\n    pass\n"'
case_ "the benchmark fixture outside tests/performance fails" 1 "tests/unit/test_slow.py: a test using the benchmark fixture outside" "tests/unit/test_slow.py" 't = "def test_slow(benchmark):\n    benchmark.pedantic(len, args=([],), rounds=20, iterations=1)\n"'
case_ "a performance file without the marker fails" 1 "no module-level pytestmark = pytest.mark.performance" "$B" 't = t.replace("pytestmark = pytest.mark.performance", "")'
case_ "a plain benchmark() call fails" 1 "benchmark\(\.\.\.\) lets pytest-benchmark choose the rounds" "$B" 't = t.replace("result = benchmark.pedantic(label, args=(blend, 250), rounds=20, iterations=80000, warmup_rounds=2)", "result = benchmark(label, blend, 250)")'
case_ "pedantic without iterations fails" 1 "benchmark.pedantic needs rounds= and iterations=" "$B" 't = t.replace("args=(blend, 250), rounds=20, iterations=80000, warmup_rounds=2", "args=(blend, 250), rounds=20")'
case_ "an async benchmark test fails" 1 "an async test with the benchmark fixture" "$B" 't = t.replace("def test_quote(benchmark)", "async def test_quote(benchmark)")'
case_ "a memory limit whose test sets no peak_bytes is a warning" 0 "test_build_flavour_index sets no extra_info\['peak_bytes'\]" "$B" 't = t.replace("    benchmark.extra_info[\"peak_bytes\"] = peak_bytes(build_flavour_index, cat)\n", "")'
case_ "--benchmark-compare-fail in the Makefile fails" 1 "Makefile:[0-9]+: a stored pytest-benchmark result never decides" "Makefile" 't += "\nperf-old:\n\tuv run pytest tests/performance --benchmark-compare=baseline --benchmark-compare-fail=median:12%\n"'
case_ "--benchmark-autosave in a workflow fails" 1 "a stored pytest-benchmark result never decides" ".github/workflows/performance.yml" 't = t.replace("run: make perf-pr", "run: make perf-pr && uv run pytest --benchmark-autosave")'
case_ "xdist on a performance command fails" 1 "xdist on a performance command" "Makefile" 't += "\nperf-fast:\n\tuv run pytest -m performance -n auto\n"'
case_ "an unpinned pip install uv fails" 1 "uv installed without a version" ".github/workflows/performance.yml" 't = t.replace("      - name: Old against new, report only\n", "      - run: pip install uv\n      - name: Old against new, report only\n")'
case_ "an action pinned by tag fails" 1 "astral-sh/setup-uv@v10 is not pinned to a full commit SHA" ".github/workflows/performance.yml" 't = t.replace("astral-sh/setup-uv@1db35dd8eee11c5894872e0b383ae6c406cf738d # v10.4.0", "astral-sh/setup-uv@v10", 1)'
case_ "a paths filter fails" 1 "paths filter on the performance workflow" ".github/workflows/performance.yml" 't = t.replace("  pull_request:\n", "  pull_request:\n    paths: [\"src/**\"]\n")'
case_ "a release: trigger fails" 1 "release: trigger runs after the release is published" ".github/workflows/performance.yml" 't = t.replace("  workflow_call:\n", "  workflow_call:\n  release:\n    types: [published]\n")'
case_ "continue-on-error fails" 1 "the verdict's exit status is masked" ".github/workflows/performance.yml" 't = t.replace("        run: make perf-release", "        run: make perf-release\n        continue-on-error: true")'
case_ "the release job on a hosted runner fails" 1 "the release job must run on \[self-hosted, perf-runner-01\]" ".github/workflows/performance.yml" 't = t.replace("runs-on: [self-hosted, perf-runner-01]", "runs-on: ubuntu-latest")'
case_ "the pull-request job on the self-hosted runner is a warning" 0 "pull-request reports run on GitHub-hosted runners" ".github/workflows/performance.yml" 't = t.replace("runs-on: ubuntu-26.04", "runs-on: [self-hosted, perf-runner-01]", 1)'
case_ "no publishing job that needs the comparison fails" 1 "no publishing job needs the performance release job" ".github/workflows/release.yml" 't = t.replace("needs: [performance]", "needs: []")'
case_ "the runner script not copied fails" 1 "run-python-performance.sh not copied in" "scripts/run-python-performance.sh" 'import os; os.remove(path); raise SystemExit'
case_ "no perf-release target fails" 1 "no perf-release target" "Makefile" 't = t.replace("perf-release:", "perf-rel:")'
case_ "perf inside make test is a warning" 0 "a perf target is part of make test" "Makefile" 't += "\ntest: perf-pr\n"'
case_ ".venv not ignored is a warning" 0 ".venv/ is not ignored" ".gitignore" 't = t.replace(".venv/\n", "")'

out="$(/bin/bash "$SCRIPT" --help 2>&1)"; code=$?
[ "$code" -eq 2 ] && echo "PASS: an option is a usage error" || { echo "FAIL: option (exit $code)"; FAILURES=$((FAILURES + 1)); }
mkdir -p "$TMP/empty"
out="$(/bin/bash "$SCRIPT" "$TMP/empty" 2>&1)"; code=$?
[ "$code" -eq 2 ] && grep -F "no pyproject.toml" > /dev/null <<<"$out" && echo "PASS: a folder without pyproject.toml is a usage error" || { echo "FAIL: no pyproject (exit $code)"; FAILURES=$((FAILURES + 1)); }

[ "$FAILURES" -eq 0 ] && echo "All validate-python-performance-setup tests passed." || echo "$FAILURES validate-python-performance-setup test(s) failed."
exit "$FAILURES"
