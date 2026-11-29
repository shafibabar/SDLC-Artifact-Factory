#!/bin/bash
# Synthetic-input test for python-performance-test's runner: a real git
# repository, a fake `uv` on PATH whose `uv sync --frozen` writes a fake
# interpreter into the tree's .venv, and that interpreter's `-m pytest` writes
# pytest-benchmark-shaped JSON (with the tree's commit) and logs which tree each
# round ran in. Needs no uv, no pytest-benchmark and no scipy.
set -uo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../lib/harness.sh"
# GitHub Actions sets these on every job; the tests set them only where a case needs them.
unset RUNNER_ENVIRONMENT RUNNER_NAME
SCRIPT="$REPO_ROOT/skills/python-performance-test/scripts/run-python-performance.sh"
TMP="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$TMP"' EXIT
FAILURES=0
pass() { echo "PASS: $1"; }
fail() { echo "FAIL: $1"; FAILURES=$((FAILURES + 1)); }

mkdir -p "$TMP/bin"
# The fake interpreter, copied into each tree's .venv/bin/python by `uv sync`.
cat > "$TMP/fakepython" <<'EOF'
#!/bin/bash
here="$(pwd -P)"
if [ "$1" = "-c" ]; then
  if [ -f python-version.txt ]; then cat python-version.txt; else echo "3.14.4"; fi
  if [ -f prefix.txt ]; then cat prefix.txt; else echo "$here/.venv"; fi
  exit 0
fi
marker="$(cat marker.txt 2>/dev/null || echo unknown)"
echo "$marker $* | PYTHONHASHSEED=${PYTHONHASHSEED:-unset} PYTEST_ADDOPTS=${PYTEST_ADDOPTS:-unset} VIRTUAL_ENV=${VIRTUAL_ENV:-unset}" >> "$FAKE_LOG"
if [ -f fail.txt ]; then echo "FAILED tests/performance/test_x.py::test_label"; exit 1; fi
json=""
prev=""
for a in "$@"; do
  if [ "$prev" = "--benchmark-json" ]; then json="$a"; fi
  prev="$a"
done
commit="$(git rev-parse HEAD)"
printf '{"machine_info": {"python_version": "3.14.4"}, "commit_info": {"id": "%s"}, "benchmarks": [{"name": "test_label", "stats": {"data": [1e-07], "rounds": 20, "iterations": 100}, "extra_info": {}}], "version": "5.3.1"}\n' "$commit" > "$json"
echo "1 passed"
EOF
chmod +x "$TMP/fakepython"
cat > "$TMP/bin/uv" <<EOF
#!/bin/bash
if [ "\$1" = "--version" ]; then echo "uv 0.13.10 (fake)"; exit 0; fi
if [ "\$1" = "sync" ] && [ "\$2" = "--frozen" ]; then
  [ -f sync-fail.txt ] && { echo "error: the lockfile needs to be updated"; exit 2; }
  mkdir -p .venv/bin && cp "$TMP/fakepython" .venv/bin/python
  echo "\$(cat marker.txt) sync" >> "\$FAKE_LOG"
  exit 0
fi
echo "unexpected uv call: \$*" >&2; exit 9
EOF
chmod +x "$TMP/bin/uv"
export FAKE_LOG="$TMP/calls.log"

# repo <dir>: v0.1.0 (marker old), then a new commit (marker new), settings committed.
repo() {
  local d="$1"
  rm -rf "$d"; mkdir -p "$d/perf" "$d/tests/performance"
  (
    cd "$d" || exit 1
    git init -q -b main
    git config user.name test; git config user.email test@example.invalid
    printf '[project]\nname = "x"\n' > pyproject.toml
    printf 'version = 1\n' > uv.lock
    echo old > marker.txt
    printf 'perf-out/\n.venv/\n' > .gitignore
    printf '# settings\nrounds 10\nrelease_tags v*\n' > perf/settings.conf
    git add -A; git commit -qm one; git tag v0.1.0
    echo new > marker.txt
    git commit -qam two
  )
}

run() { ( cd "$1" && PATH="$TMP/bin:$PATH" /bin/bash "$SCRIPT" "${@:2}" . ) 2>&1; }

repo "$TMP/r"; : > "$FAKE_LOG"
out="$(cd "$TMP/r" && VIRTUAL_ENV=/elsewhere PYTEST_ADDOPTS="-n auto" UV_PROJECT_ENVIRONMENT=/shared PATH="$TMP/bin:$PATH" /bin/bash "$SCRIPT" --mode pr --old v0.1.0 . 2>&1)"; code=$?
[ "$code" -eq 0 ] && grep -F "Run complete: 10 rounds" > /dev/null <<<"$out" && pass "pr run completes" || { fail "pr run completes (exit $code)"; printf '%s\n' "$out" | head -5; }
grep -F "old sync" "$FAKE_LOG" > /dev/null && grep -F "new sync" "$FAKE_LOG" > /dev/null && pass "each tree gets its own environment (uv sync --frozen in each)" || fail "syncs: $(grep sync "$FAKE_LOG")"
seq="$(grep -v ' sync$' "$FAKE_LOG" | awk '{ print $1 }' | tr '\n' ' ')"
want="old new new old old new new old old new new old old new new old old new new old "
[ "$seq" = "$want" ] && pass "rounds alternate, the first side switching each round" || fail "order was: $seq"
first="$(grep -v ' sync$' "$FAKE_LOG" | head -1)"
grep -E -- "-m pytest -m performance --benchmark-only -p no:xdist -p no:cacheprovider -o addopts= -q --benchmark-json .*/old-001\.json tests/performance" > /dev/null <<<"$first" && pass "pytest is called with -m performance --benchmark-only -p no:xdist and cleared addopts" || fail "pytest arguments: $first"
grep -F "PYTHONHASHSEED=0 PYTEST_ADDOPTS=unset VIRTUAL_ENV=unset" > /dev/null <<<"$first" && pass "PYTEST_ADDOPTS and VIRTUAL_ENV cleared, PYTHONHASHSEED fixed" || fail "environment: $first"
n_old="$(ls "$TMP/r/perf-out" | grep -c '^old-0[0-9][0-9]\.json$')"; n_new="$(ls "$TMP/r/perf-out" | grep -c '^new-0[0-9][0-9]\.json$')"
[ "$n_old" -eq 10 ] && [ "$n_new" -eq 10 ] && pass "one JSON file per round and side" || fail "files: old $n_old new $n_new"
old_sha="$(git -C "$TMP/r" rev-parse v0.1.0)"
grep -F "\"id\": \"$old_sha\"" "$TMP/r/perf-out/old-001.json" > /dev/null && pass "the old rounds ran in the old commit's tree" || fail "old commit in JSON: $(cat "$TMP/r/perf-out/old-001.json")"
grep -E "^old_commit=[0-9a-f]{40}$" "$TMP/r/perf-out/run.txt" > /dev/null && grep -F "status=complete" "$TMP/r/perf-out/run.txt" > /dev/null && grep -F "runner_environment=local" "$TMP/r/perf-out/run.txt" > /dev/null && grep -F "python=3.14.4" "$TMP/r/perf-out/run.txt" > /dev/null && grep -F "uv=uv 0.13.10" "$TMP/r/perf-out/run.txt" > /dev/null && pass "run.txt records commits, status, runner, Python and uv" || fail "run.txt: $(cat "$TMP/r/perf-out/run.txt")"
[ "$(git -C "$TMP/r" worktree list | wc -l | tr -d ' ')" -eq 1 ] && pass "the old worktree is removed" || fail "worktrees left: $(git -C "$TMP/r" worktree list)"

: > "$FAKE_LOG"
out="$(cd "$TMP/r" && RUNNER_ENVIRONMENT=self-hosted RUNNER_NAME=perf-runner-01 PATH="$TMP/bin:$PATH" /bin/bash "$SCRIPT" --mode release . 2>&1)"; code=$?
[ "$code" -eq 0 ] && grep -F "old_ref=v0.1.0" "$TMP/r/perf-out/run.txt" > /dev/null && grep -F "runner_name=perf-runner-01" "$TMP/r/perf-out/run.txt" > /dev/null && grep -F "runner_environment=self-hosted" "$TMP/r/perf-out/run.txt" > /dev/null && pass "release: the old code is the last release tag; runner recorded" || fail "release default old (exit $code): $out"

git -C "$TMP/r" tag v0.2.0
out="$(run "$TMP/r" --mode release)"; code=$?
grep -F "old_ref=v0.1.0" "$TMP/r/perf-out/run.txt" > /dev/null && pass "release of a tagged HEAD compares with the tag before it" || fail "tagged HEAD: $(grep old_ref "$TMP/r/perf-out/run.txt")"

( cd "$TMP/r" && git checkout -q -b feature && echo newer > marker.txt && git commit -qam three && git branch -q base main )
out="$(run "$TMP/r" --mode pr --base base)"; code=$?
grep -F "old_ref=merge-base HEAD base" "$TMP/r/perf-out/run.txt" > /dev/null && pass "pr: the old code is the merge base" || fail "pr merge base (exit $code): $out"

repo "$TMP/f"; git -C "$TMP/f" tag -d v0.1.0 > /dev/null
: > "$FAKE_LOG"
out="$(run "$TMP/f" --mode release)"; code=$?
[ "$code" -eq 0 ] && grep -F "old_commit=none" "$TMP/f/perf-out/run.txt" > /dev/null && [ ! -f "$TMP/f/perf-out/old-001.json" ] && [ "$(grep -vc ' sync$' "$FAKE_LOG")" -eq 10 ] && pass "first release: only the new code runs" || fail "first release (exit $code): $out"
out="$(run "$TMP/f" --mode pr --old HEAD)"; code=$?
[ "$code" -eq 2 ] && grep -F "same commit" > /dev/null <<<"$out" && pass "old equal to new: no result" || fail "same commit (exit $code): $out"

repo "$TMP/d"; echo dirty > "$TMP/d/extra.py"
out="$(run "$TMP/d" --mode pr --old v0.1.0)"; code=$?
[ "$code" -eq 2 ] && grep -F "uncommitted or untracked" > /dev/null <<<"$out" && pass "a dirty tree is refused" || fail "dirty tree (exit $code): $out"

repo "$TMP/s"; ( cd "$TMP/s" && printf '# settings\nrounds 5\n' > perf/settings.conf && git commit -qam five )
out="$(run "$TMP/s" --mode pr --old v0.1.0)"; code=$?
[ "$code" -eq 2 ] && grep -F "at least 10" > /dev/null <<<"$out" && pass "fewer than 10 rounds is refused" || fail "rounds 5 (exit $code): $out"

repo "$TMP/l"; ( cd "$TMP/l" && git rm -q uv.lock && git commit -qm nolock )
out="$(run "$TMP/l" --mode pr --old v0.1.0)"; code=$?
[ "$code" -eq 2 ] && grep -F "no uv.lock" > /dev/null <<<"$out" && pass "a project without uv.lock is refused" || fail "no lock (exit $code): $out"

repo "$TMP/y"; ( cd "$TMP/y" && touch sync-fail.txt && git add sync-fail.txt && git commit -qm stale )
out="$(run "$TMP/y" --mode pr --old v0.1.0)"; code=$?
[ "$code" -eq 2 ] && grep -F "uv sync --frozen failed" > /dev/null <<<"$out" && pass "a failing uv sync gives no result" || fail "sync failure (exit $code): $out"

repo "$TMP/x"; ( cd "$TMP/x" && touch fail.txt && git add fail.txt && git commit -qm breaks )
out="$(run "$TMP/x" --mode pr --old v0.1.0)"; code=$?
[ "$code" -eq 2 ] && grep -F "pytest exited 1" > /dev/null <<<"$out" && [ ! -f "$TMP/x/perf-out/run.txt" ] && pass "a failing round gives no result and no run.txt" || fail "failing round (exit $code): $out"
[ "$(git -C "$TMP/x" worktree list | wc -l | tr -d ' ')" -eq 1 ] && pass "the worktree is removed after a failure too" || fail "worktree left after failure"

repo "$TMP/v"; ( cd "$TMP/v" && echo 3.13.9 > python-version.txt && git add python-version.txt && git commit -qm older-python )
out="$(run "$TMP/v" --mode pr --old v0.1.0)"; code=$?
[ "$code" -eq 2 ] && grep -F "different Python versions" > /dev/null <<<"$out" && pass "two Python versions are refused" || fail "python versions (exit $code): $out"

repo "$TMP/p"; ( cd "$TMP/p" && echo /shared/env > prefix.txt && git add prefix.txt && git commit -qm shared-env )
out="$(run "$TMP/p" --mode pr --old v0.1.0)"; code=$?
[ "$code" -eq 2 ] && grep -F "interpreter lives outside its tree" > /dev/null <<<"$out" && pass "an environment outside the tree is refused" || fail "shared env (exit $code): $out"

out="$(run "$TMP/r" --mode nightly)"; code=$?
[ "$code" -eq 2 ] && pass "an unknown mode is refused" || fail "unknown mode (exit $code)"

[ "$FAILURES" -eq 0 ] && echo "All run-python-performance tests passed." || echo "$FAILURES run-python-performance test(s) failed."
exit "$FAILURES"
