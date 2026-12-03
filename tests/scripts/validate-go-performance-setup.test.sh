#!/bin/bash
# Synthetic-input test for go-performance-test's setup validator. The good
# product is assembled from the skill's own templates (settings, Makefile lines,
# workflows, benchmark file), so the templates are proven to pass; each case
# then breaks one rule. Needs no Go and no benchstat.
set -uo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../lib/harness.sh"
SKILL="$REPO_ROOT/skills/go-performance-test"
SCRIPT="$SKILL/scripts/validate-go-performance-setup.sh"
TMP="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$TMP"' EXIT
FAILURES=0

# good <dir>: a product built from the templates' code blocks.
good() {
  python3 -I - "$SKILL" "$1" <<'PY'
import os, re, sys
skill, root = sys.argv[1:3]
def blocks(name):
    text = open(os.path.join(skill, "templates", name), encoding="utf-8").read()
    return re.findall(r"^### `([^`]+)`[^\n]*\n\n```[a-z]*\n(.*?)^```", text, re.M | re.S)
files = {}
for t in ("settings.md", "make-targets.md", "workflows.md", "benchmark-file.md"):
    for path, body in blocks(t):
        path = path.replace("<package>", "dyelot").replace("<name>", "dyelot")
        if path == "Makefile (the performance lines)":
            path = "Makefile"
        if path.startswith(".gitignore"):
            path = ".gitignore"
        files[path] = body
files["Makefile"] = files["Makefile"] + "\n.PHONY: ci\nci:\n\tgo test ./...\n"
files["go.mod"] = "module example.com/dyelot\n\ngo 1.27\n"
files["scripts/run-go-performance.sh"] = "#!/bin/bash\n"
files["scripts/check-go-performance.sh"] = "#!/bin/bash\n"
files["artifacts/dyelot/design/nfr-specification.md"] = "| NFR-PERF-01 | match within 50 µs |\n"
for path, body in files.items():
    full = os.path.join(root, path)
    os.makedirs(os.path.dirname(full), exist_ok=True)
    open(full, "w", encoding="utf-8").write(body)
PY
}

# edit <dir> <file> <python on s>
edit() {
  python3 -I - "$1/$2" "$3" <<'PY'
import sys
p, code = sys.argv[1:3]
s = open(p, encoding="utf-8").read()
exec(code)
open(p, "w", encoding="utf-8").write(s)
PY
}

# case_ <name> <expected exit> <regex> <file> <python on s>
case_() {
  local name="$1" want="$2" pattern="$3" file="$4" code="$5"
  rm -rf "$TMP/p"; mkdir -p "$TMP/p"; good "$TMP/p"
  [ -n "$file" ] && edit "$TMP/p" "$file" "$code"
  local out rc
  out="$(/bin/bash "$SCRIPT" "$TMP/p" 2>&1)"; rc=$?
  if [ "$rc" -eq "$want" ] && grep -E "$pattern" > /dev/null <<<"$out"; then
    echo "PASS: $name"
  else
    echo "FAIL: $name (exit $rc, want $want; pattern '$pattern')"
    printf '%s\n' "$out" | sed 's/^/    /' | head -12
    FAILURES=$((FAILURES + 1))
  fi
}

case_ "the templates pass (0 FAIL)" 0 "^0 FAIL, 2 WARN$" "" ""
case_ "the default percentage is a warning, not a pass" 0 "WARN: perf/settings.conf:[0-9]+: the sec/op percentage is the skill's default" "" ""
case_ "benchstat @latest fails" 1 "benchstat must be pinned" Makefile 's = s.replace("@$(BENCHSTAT_VERSION)", "@latest")'
case_ "BENCHSTAT_VERSION not a pseudo-version fails" 1 "BENCHSTAT_VERSION must be a pseudo-version" Makefile 's = s.replace("v0.0.0-20261117185222-4febdb082b2c", "master")'
case_ "an action pinned by tag fails" 1 "actions/checkout@v7 is not pinned" .github/workflows/performance.yml 's = s.replace("actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1 # v7.0.1", "actions/checkout@v7", 1)'
case_ "a paths filter fails" 1 "paths filter on the performance workflow" .github/workflows/performance.yml 's = s.replace("  pull_request:\n", "  pull_request:\n    paths: [\"internal/**\"]\n")'
case_ "a release: trigger fails" 1 "release: trigger runs after the release is published" .github/workflows/performance.yml 's = s.replace("  workflow_call:\n", "  workflow_call:\n  release:\n    types: [published]\n")'
case_ "continue-on-error fails" 1 "exit status is masked" .github/workflows/performance.yml 's = s.replace("run: make perf-release", "run: make perf-release\n        continue-on-error: true")'
case_ "the release job on a hosted runner fails" 1 "release job must run on \[self-hosted, perf-runner-01\]" .github/workflows/performance.yml 's = s.replace("runs-on: [self-hosted, perf-runner-01]", "runs-on: ubuntu-latest")'
case_ "the release job on another self-hosted label fails" 1 "release job must run on" .github/workflows/performance.yml 's = s.replace("perf-runner-01]", "build-box]")'
case_ "no publishing job needing the comparison fails" 1 "no publishing job needs the performance release job" .github/workflows/release.yml 's = s.replace("needs: [performance]", "needs: []")'
case_ "pull-request reports on a self-hosted runner warn" 0 "WARN: .*pull-request reports run on GitHub-hosted runners" .github/workflows/performance.yml 's = s.replace("runs-on: ubuntu-26.04", "runs-on: [self-hosted, linux]")'
case_ "a benchmark file without the perf tag fails" 1 "outside a //go:build perf file" internal/dyelot/dyelot_perf_test.go 's = s.replace("//go:build perf\n\n", "")'
case_ "a b.N loop fails" 1 "BenchmarkLabel: loops on b.N" internal/dyelot/dyelot_perf_test.go 's = s.replace("for b.Loop() {\n\t\tLabel(lot, 250)", "for i := 0; i < b.N; i++ {\n\t\tLabel(lot, 250)")'
case_ "b.Loop mixed with a b.N loop fails" 1 "BenchmarkLabel: mixes b.Loop\(\) with a b.N loop" internal/dyelot/dyelot_perf_test.go 's = s.replace("\t\tLabel(lot, 250)\n\t}\n}", "\t\tLabel(lot, 250)\n\t}\n\tfor i := 0; i < b.N; i++ {\n\t}\n}")'
case_ "a limit without a requirement id fails" 1 "an absolute limit needs the requirement id" perf/settings.conf 's = s + "limit Label sec/op 0.000001\n"'
case_ "a limit whose id is not in artifacts warns" 0 "WARN: .*NFR-PERF-09 not found under artifacts" perf/settings.conf 's = s + "limit Label sec/op 0.000001 NFR-PERF-09\n"'
case_ "a threshold with an invented source fails" 1 "needs the requirement id it comes from" perf/settings.conf 'import re; s = re.sub(r"(?m)^(max_increase\s+sec/op\s+\d+\s+)default-unverified", r"\1seems-fine", s)'
case_ "no sec/op threshold fails" 1 "no max_increase sec/op line" perf/settings.conf 'import re; s = re.sub(r"(?m)^max_increase\s+sec/op.*\n", "", s)'
case_ "fewer than 10 rounds fails" 1 "rounds must be fixed in advance, at least 10" perf/settings.conf 'import re; s = re.sub(r"(?m)^rounds\s+\d+", "rounds 5", s)'
case_ "no release_runner fails" 1 "no release_runner" perf/settings.conf 'import re; s = re.sub(r"(?m)^release_runner.*\n", "", s)'
case_ "a perf target missing fails" 1 "no perf-release target" Makefile 's = s.replace("perf-release: ##", "perf-final: ##")'
case_ "perf-out not ignored warns" 0 "WARN: .gitignore: perf-out/ is not ignored" .gitignore 's = s.replace("perf-out/\n", "")'
rm -rf "$TMP/p"; mkdir -p "$TMP/p"; good "$TMP/p"; rm "$TMP/p/scripts/check-go-performance.sh"
out="$(/bin/bash "$SCRIPT" "$TMP/p" 2>&1)"; rc=$?
if [ "$rc" -eq 1 ] && grep -F "check-go-performance.sh not copied in" > /dev/null <<<"$out"; then echo "PASS: a missing script fails"; else echo "FAIL: a missing script (exit $rc)"; FAILURES=$((FAILURES + 1)); fi
out="$(/bin/bash "$SCRIPT" "$TMP/nowhere" 2>&1)"; rc=$?
if [ "$rc" -eq 2 ]; then echo "PASS: no go.mod is a usage error"; else echo "FAIL: no go.mod (exit $rc)"; FAILURES=$((FAILURES + 1)); fi

[ "$FAILURES" -eq 0 ] && echo "All validate-go-performance-setup tests passed." || echo "$FAILURES validate-go-performance-setup test(s) failed."
exit "$FAILURES"
