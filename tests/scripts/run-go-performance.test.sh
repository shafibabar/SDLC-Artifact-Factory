#!/bin/bash
# Synthetic-input test for go-performance-test's runner: a real git repository
# and a fake `go` on PATH that prints benchmark output and logs which tree each
# round ran in. Needs no Go toolchain and no benchstat.
set -uo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../lib/harness.sh"
# GitHub Actions sets these on every job; the tests set them only where a case needs them.
unset RUNNER_ENVIRONMENT RUNNER_NAME
SCRIPT="$REPO_ROOT/skills/go-performance-test/scripts/run-go-performance.sh"
TMP="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$TMP"' EXIT
FAILURES=0
pass() { echo "PASS: $1"; }
fail() { echo "FAIL: $1"; FAILURES=$((FAILURES + 1)); }

# The fake go: `go env GOVERSION` prints FAKE_GOVERSION (or a per-tree file),
# `go test ...` appends "<tree marker> <args>" to $TMP/calls.log and prints
# one benchmark line per name in the tree's bench-names file.
mkdir -p "$TMP/bin"
cat > "$TMP/bin/go" <<'EOF'
#!/bin/bash
if [ "$1" = "env" ]; then
  if [ -f go-version.txt ]; then cat go-version.txt; else echo "${FAKE_GOVERSION:-go1.27.4}"; fi
  exit 0
fi
marker="$(cat marker.txt 2>/dev/null || echo unknown)"
echo "$marker $*" >> "$FAKE_LOG"
if [ -f fail.txt ]; then echo "--- FAIL: BenchmarkX" ; exit 1; fi
echo "goos: linux"
echo "cpu: Fake CPU @ 2.0GHz"
while IFS= read -r name; do
  printf 'Benchmark%s-4   \t1000\t   1000 ns/op\t   0 B/op\t   0 allocs/op\n' "$name"
done < names.txt
echo "PASS"
EOF
chmod +x "$TMP/bin/go"
export FAKE_LOG="$TMP/calls.log"

# repo <dir>: v0.1.0 (marker old), then a new commit (marker new), settings committed.
repo() {
  local d="$1"
  rm -rf "$d"; mkdir -p "$d/perf"
  (
    cd "$d" || exit 1
    git init -q -b main
    git config user.name test; git config user.email test@example.invalid
    printf 'module example.com/x\n\ngo 1.27\n' > go.mod
    printf 'Nearest\nLabel\n' > names.txt
    echo old > marker.txt
    printf 'perf-out/\n' > .gitignore
    printf '# settings\nbench .\npackages ./...\nrounds 10\nrelease_tags v*\n' > perf/settings.conf
    git add -A; git commit -qm one; git tag v0.1.0
    echo new > marker.txt
    git commit -qam two
  )
}

run() { ( cd "$1" && PATH="$TMP/bin:$PATH" /bin/bash "$SCRIPT" "${@:2}" . ) 2>&1; }

repo "$TMP/r"; : > "$FAKE_LOG"
out="$(run "$TMP/r" --mode pr --old v0.1.0)"; code=$?
[ "$code" -eq 0 ] && grep -F "Run complete: 10 rounds" > /dev/null <<<"$out" && pass "pr run completes" || { fail "pr run completes (exit $code)"; printf '%s\n' "$out" | head -5; }
seq="$(awk '{ print $1 }' "$FAKE_LOG" | tr '\n' ' ')"
want="old new new old old new new old old new new old old new new old old new new old "
[ "$seq" = "$want" ] && pass "rounds alternate, the first side switching each round" || fail "order was: $seq"
grep -E -- "test -run \^\\$ -bench \. -benchmem -count 1 -tags perf \./\.\.\." "$FAKE_LOG" > /dev/null && pass "go test is called with -run '^\$' -benchmem -count 1 -tags perf" || fail "go test arguments: $(head -1 "$FAKE_LOG")"
n_old="$(grep -c '^BenchmarkNearest' "$TMP/r/perf-out/old.txt")"; n_new="$(grep -c '^BenchmarkNearest' "$TMP/r/perf-out/new.txt")"
[ "$n_old" -eq 10 ] && [ "$n_new" -eq 10 ] && pass "old.txt and new.txt hold one result per round" || fail "results: old $n_old new $n_new"
grep -E "^old_commit=[0-9a-f]{40}$" "$TMP/r/perf-out/run.txt" > /dev/null && grep -F "status=complete" "$TMP/r/perf-out/run.txt" > /dev/null && grep -F "runner_environment=local" "$TMP/r/perf-out/run.txt" > /dev/null && grep -F "cpu: Fake CPU" "$TMP/r/perf-out/run.txt" > /dev/null && pass "run.txt records commits, status, runner and machine" || fail "run.txt: $(cat "$TMP/r/perf-out/run.txt")"
[ "$(git -C "$TMP/r" worktree list | wc -l | tr -d ' ')" -eq 1 ] && pass "the old worktree is removed" || fail "worktrees left: $(git -C "$TMP/r" worktree list)"

: > "$FAKE_LOG"
out="$(cd "$TMP/r" && RUNNER_ENVIRONMENT=self-hosted RUNNER_NAME=perf-runner-01 PATH="$TMP/bin:$PATH" /bin/bash "$SCRIPT" --mode release . 2>&1)"; code=$?
[ "$code" -eq 0 ] && grep -F "old_ref=v0.1.0" "$TMP/r/perf-out/run.txt" > /dev/null && grep -F "runner_name=perf-runner-01" "$TMP/r/perf-out/run.txt" > /dev/null && pass "release: the old code is the last release tag; runner name recorded" || fail "release default old (exit $code): $out"

git -C "$TMP/r" tag v0.2.0
: > "$FAKE_LOG"
out="$(cd "$TMP/r" && PATH="$TMP/bin:$PATH" /bin/bash "$SCRIPT" --mode release . 2>&1)"; code=$?
grep -F "old_ref=v0.1.0" "$TMP/r/perf-out/run.txt" > /dev/null && pass "release of a tagged HEAD compares with the tag before it" || fail "tagged HEAD: $(grep old_ref "$TMP/r/perf-out/run.txt")"

( cd "$TMP/r" && git checkout -q -b feature && echo newer > marker.txt && git commit -qam three && git branch -q base main )
out="$(run "$TMP/r" --mode pr --base base)"; code=$?
grep -F "old_ref=merge-base HEAD base" "$TMP/r/perf-out/run.txt" > /dev/null && pass "pr: the old code is the merge base" || fail "pr merge base (exit $code): $out"

repo "$TMP/f"; git -C "$TMP/f" tag -d v0.1.0 > /dev/null
: > "$FAKE_LOG"
out="$(run "$TMP/f" --mode release)"; code=$?
[ "$code" -eq 0 ] && grep -F "old_commit=none" "$TMP/f/perf-out/run.txt" > /dev/null && [ ! -f "$TMP/f/perf-out/old.txt" ] && [ "$(wc -l < "$FAKE_LOG" | tr -d ' ')" -eq 10 ] && pass "first release: only the new code runs" || fail "first release (exit $code): $out"
out="$(run "$TMP/f" --mode pr --old HEAD)"; code=$?
[ "$code" -eq 2 ] && grep -F "same commit" > /dev/null <<<"$out" && pass "old equal to new: no result" || fail "same commit (exit $code): $out"

repo "$TMP/d"; echo dirty > "$TMP/d/extra.go"
out="$(run "$TMP/d" --mode pr --old v0.1.0)"; code=$?
[ "$code" -eq 2 ] && grep -F "uncommitted or untracked" > /dev/null <<<"$out" && pass "a dirty tree is refused" || fail "dirty tree (exit $code): $out"

repo "$TMP/s"; ( cd "$TMP/s" && printf '# settings\nbench .\nrounds 5\n' > perf/settings.conf && git commit -qam five )
out="$(run "$TMP/s" --mode pr --old v0.1.0)"; code=$?
[ "$code" -eq 2 ] && grep -F "at least 10" > /dev/null <<<"$out" && pass "fewer than 10 rounds is refused" || fail "rounds 5 (exit $code): $out"

repo "$TMP/x"; ( cd "$TMP/x" && touch fail.txt && git add fail.txt && git commit -qm breaks )
out="$(run "$TMP/x" --mode pr --old v0.1.0)"; code=$?
[ "$code" -eq 2 ] && grep -F "go test exited 1" > /dev/null <<<"$out" && [ ! -f "$TMP/x/perf-out/run.txt" ] && pass "a failing round gives no result and no run.txt" || fail "failing round (exit $code): $out"
[ "$(git -C "$TMP/x" worktree list | wc -l | tr -d ' ')" -eq 1 ] && pass "the worktree is removed after a failure too" || fail "worktree left after failure"

repo "$TMP/v"; ( cd "$TMP/v" && echo go1.26.11 > go-version.txt && git add go-version.txt && git commit -qm older-go )
out="$(run "$TMP/v" --mode pr --old v0.1.0)"; code=$?
[ "$code" -eq 2 ] && grep -F "different Go versions" > /dev/null <<<"$out" && pass "two Go versions are refused" || fail "go versions (exit $code): $out"

out="$(run "$TMP/r" --mode nightly)"; code=$?
[ "$code" -eq 2 ] && pass "an unknown mode is refused" || fail "unknown mode (exit $code)"

[ "$FAILURES" -eq 0 ] && echo "All run-go-performance tests passed." || echo "$FAILURES run-go-performance test(s) failed."
exit "$FAILURES"
