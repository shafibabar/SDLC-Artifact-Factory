#!/usr/bin/env bash
# Tests for scripts/validate-skill-structure.sh
# All tests use synthetic skill directories in a temp scratch dir — no live model call.

set -uo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
SCRIPT="$REPO_ROOT/scripts/validate-skill-structure.sh"
SCRATCH="$(mktemp -d)"
PASS=0; FAIL=0

pass() { echo "PASS: $1"; PASS=$((PASS+1)); }
fail() { echo "FAIL: $1"; FAIL=$((FAIL+1)); }

assert_exit0() {
  local label="$1"; shift
  if bash "$@" > /dev/null 2>&1; then pass "$label"; else fail "$label"; fi
}
assert_exit1() {
  local label="$1"; shift
  if bash "$@" > /dev/null 2>&1; then fail "$label"; else pass "$label"; fi
}
assert_output_contains() {
  local label="$1" pattern="$2"; shift 2
  local out; out="$(bash "$@" 2>&1)"
  if echo "$out" | grep "$pattern" >/dev/null; then pass "$label"; else fail "$label — expected '$pattern' in output"; fi
}

# ── Helpers ──────────────────────────────────────────────────────────────────

make_skill() {
  # make_skill <dir> <frontmatter_block> <body_content>
  local dir="$1" fm="$2" body="$3"
  mkdir -p "$dir"
  printf -- '---\n%s\n---\n\n%s\n' "$fm" "$body" > "$dir/SKILL.md"
}

GOOD_FM="name: test-skill
description: >
  Test skill for validation.
version: 1.0.0
phase: implement
owner: backend-engineer
created: 2026-01-01
tags: [test]"

# ── 1. Missing required field ─────────────────────────────────────────────────
D="$SCRATCH/missing-field"
make_skill "$D" "name: test-skill
description: Test.
version: 1.0.0
phase: implement
owner: backend-engineer
created: 2026-01-01" "Body content."
# tags is missing
assert_exit1 "exits 1 when required field (tags) is missing" "$SCRIPT" "$D/SKILL.md"
assert_output_contains "reports missing field name" "missing required field: tags" "$SCRIPT" "$D/SKILL.md"

# ── 2. All required fields present in order — passes ─────────────────────────
D="$SCRATCH/all-fields"
make_skill "$D" "$GOOD_FM" "Body content."
assert_exit0 "exits 0 when all required fields present in order" "$SCRIPT" "$D/SKILL.md"

# ── 3. Body over 200 lines — flagged ─────────────────────────────────────────
D="$SCRATCH/long-body"
long_body="$(printf 'Line %d\n' $(seq 1 201) | tr '\n' '\n')"
make_skill "$D" "$GOOD_FM" "$long_body"
assert_exit1 "exits 1 when body exceeds 200 lines" "$SCRIPT" "$D/SKILL.md"
assert_output_contains "reports line count in failure" "threshold 200" "$SCRIPT" "$D/SKILL.md"

# ── 4. Body exactly 200 lines — passes ───────────────────────────────────────
D="$SCRATCH/exact-200"
exact_body="$(printf 'Line %d\n' $(seq 1 200))"
make_skill "$D" "$GOOD_FM" "$exact_body"
assert_exit0 "exits 0 when body is exactly 200 lines" "$SCRIPT" "$D/SKILL.md"

# ── 5. Body mentions reference file that exists — passes ─────────────────────
D="$SCRATCH/ref-exists"
mkdir -p "$D/references"
echo "# Ref" > "$D/references/output-format-template.md"
make_skill "$D" "$GOOD_FM" "See references/output-format-template.md for the template."
assert_exit0 "exits 0 when mentioned reference file exists" "$SCRIPT" "$D/SKILL.md"

# ── 6. Body mentions reference file that does NOT exist — fails ──────────────
D="$SCRATCH/ref-missing"
make_skill "$D" "$GOOD_FM" "See references/nonexistent.md for details."
assert_exit1 "exits 1 when mentioned reference file is missing on disk" "$SCRIPT" "$D/SKILL.md"
assert_output_contains "reports missing reference file" "referenced file missing on disk" "$SCRIPT" "$D/SKILL.md"

# ── 7. Reference file exists on disk but body never mentions it — fails ───────
D="$SCRATCH/orphan-ref"
mkdir -p "$D/references"
echo "# Orphan" > "$D/references/orphaned.md"
make_skill "$D" "$GOOD_FM" "Body content with no reference pointer."
assert_exit1 "exits 1 when reference file is orphaned (not mentioned in body)" "$SCRIPT" "$D/SKILL.md"
assert_output_contains "reports the orphan as unreachable (layout linter L4)" "not reachable from SKILL.md" "$SCRIPT" "$D/SKILL.md"

# ── 7b. A file reached TRANSITIVELY (body -> reference -> example) passes ─────
D="$SCRATCH/transitive"
mkdir -p "$D/references" "$D/examples"
echo 'See ../examples/enterprise.md for the multi-tenant case.' > "$D/references/guide.md"
echo "# Example" > "$D/examples/enterprise.md"
make_skill "$D" "$GOOD_FM" "Read references/guide.md when the tenant model matters."
assert_exit0 "exits 0 when a file is reachable only through another file" "$SCRIPT" "$D/SKILL.md"

# ── 7c. A missing templates/ pointer fails (all spec folders checked) ────────
D="$SCRATCH/missing-template"
make_skill "$D" "$GOOD_FM" "Copy ./templates/output.md into the artifact."
assert_exit1 "exits 1 when a mentioned templates/ file is missing" "$SCRIPT" "$D/SKILL.md"
assert_output_contains "names the missing templates/ file" "templates/output.md" "$SCRIPT" "$D/SKILL.md"

# ── 7e. A bare scripts/ path means repo-root scripts — not checked ──────────
D="$SCRATCH/repo-script-mention"
make_skill "$D" "$GOOD_FM" "Then run scripts/lint-manifests.py from the repo root."
assert_exit0 "exits 0 when the body names a repo-root scripts/ path" "$SCRIPT" "$D/SKILL.md"

# ── 7f. A skill-relative ./scripts/ path IS checked ─────────────────────────
D="$SCRATCH/missing-skill-script"
make_skill "$D" "$GOOD_FM" "Run ./scripts/score.sh to compute the risk."
assert_exit1 "exits 1 when a ./scripts/ file is missing" "$SCRIPT" "$D/SKILL.md"

# ── 7g. A bare templates/ path may be a PRODUCT path (Helm) — not checked ──
D="$SCRATCH/helm-templates-mention"
make_skill "$D" "$GOOD_FM" "Put the Argo Rollout in the chart's templates/rollout.yaml."
assert_exit0 "exits 0 when the body names a product templates/ path" "$SCRIPT" "$D/SKILL.md"

# ── 7d. A non-spec folder fails (layout linter L2) ──────────────────────────
D="$SCRATCH/bad-folder"
mkdir -p "$D/docs"
echo "x" > "$D/docs/a.md"
make_skill "$D" "$GOOD_FM" "See docs/a.md."
assert_exit1 "exits 1 when the skill has a non-spec folder" "$SCRIPT" "$D/SKILL.md"
assert_output_contains "reports the folder rule" "is not one of" "$SCRIPT" "$D/SKILL.md"

# ── 8. No references/ directory — passes without reference checks ─────────────
D="$SCRATCH/no-refs-dir"
make_skill "$D" "$GOOD_FM" "Body content with no references."
assert_exit0 "exits 0 when no references/ directory exists" "$SCRIPT" "$D/SKILL.md"

# ── 9. Missing SKILL.md file — exits 1 with clear message ────────────────────
assert_exit1 "exits 1 when SKILL.md does not exist" "$SCRIPT" "/nonexistent/SKILL.md"
assert_output_contains "reports file not found" "file not found" "$SCRIPT" "/nonexistent/SKILL.md"

# ── 10. No argument — exits 1 ────────────────────────────────────────────────
assert_exit1 "exits 1 when no argument provided" "$SCRIPT"

# ── Gotchas warning on rebuilt skills (skill-authoring-standards Q17) ─────────
EV="$SCRATCH/evals-root"; mkdir -p "$EV/gotcha-skill"
D="$SCRATCH/gotcha-skill"
make_skill "$D" "$GOOD_FM" "## Purpose

Body content."
out="$(SKILL_EVALS_DIR="$EV" bash "$SCRIPT" "$D/SKILL.md" 2>&1)"; rc=$?
if echo "$out" | grep "WARN: rebuilt skill (has evals) has no ## Gotchas" >/dev/null; then pass "warns when a skill with evals has no ## Gotchas"; else fail "warns when a skill with evals has no ## Gotchas"; fi
if [[ $rc -eq 0 ]]; then pass "the Gotchas warning does not fail the check"; else fail "the Gotchas warning does not fail the check"; fi
make_skill "$D" "$GOOD_FM" "## Gotchas

- **A trap.** Why. Instead."
out="$(SKILL_EVALS_DIR="$EV" bash "$SCRIPT" "$D/SKILL.md" 2>&1)"
if echo "$out" | grep "carries a ## Gotchas section" >/dev/null; then pass "passes when a skill with evals has ## Gotchas"; else fail "passes when a skill with evals has ## Gotchas"; fi
D2="$SCRATCH/no-evals-skill"
make_skill "$D2" "$GOOD_FM" "Body content."
out="$(SKILL_EVALS_DIR="$EV" bash "$SCRIPT" "$D2/SKILL.md" 2>&1)"
if echo "$out" | grep "Gotchas" >/dev/null; then fail "skips the Gotchas check for a skill with no evals"; else pass "skips the Gotchas check for a skill with no evals"; fi

# ── Another skill's reference is not a missing local file (#1569) ─────────────
X="$SCRATCH/cross"
mkdir -p "$X/other-skill/references"
echo "# Theirs" > "$X/other-skill/references/theirs.md"
make_skill "$X/other-skill" "$GOOD_FM" "Read references/theirs.md."
D="$X/borrower"
make_skill "$D" "$GOOD_FM" "The same standard as \`other-skill\`'s \`references/theirs.md\` covers."
assert_exit0 "exits 0 for a pointer to a named sibling skill's reference" "$SCRIPT" "$D/SKILL.md"
make_skill "$D" "$GOOD_FM" "This is \`other-skill\`'s standard
(\`references/theirs.md\`'s second section)."
assert_exit0 "exits 0 when the sibling is named on the line above" "$SCRIPT" "$D/SKILL.md"
make_skill "$D" "$GOOD_FM" "Read \`references/theirs.md\` first."
assert_exit1 "exits 1 when the sibling skill is not named" "$SCRIPT" "$D/SKILL.md"
make_skill "$D" "$GOOD_FM" "\`other-skill\` covers the basics.

Read \`references/theirs.md\` first."
assert_exit1 "exits 1 when the sibling is named only in another paragraph" "$SCRIPT" "$D/SKILL.md"
make_skill "$D" "$GOOD_FM" "Unlike \`other-skill\`, read \`./references/theirs.md\`."
assert_exit1 "exits 1 for a ./ pointer, which is always this skill's own" "$SCRIPT" "$D/SKILL.md"
make_skill "$D" "$GOOD_FM" "\`other-skill\`'s \`references/nowhere.md\` explains it."
assert_exit1 "exits 1 when the sibling does not have that file either" "$SCRIPT" "$D/SKILL.md"

# ── --all checks every skill in a folder ─────────────────────────────────────
A="$SCRATCH/all-mode"
make_skill "$A/fine-skill" "$GOOD_FM" "Body content."
assert_exit0 "--all exits 0 when every skill is clean" "$SCRIPT" --all "$A"
assert_output_contains "--all says how many it checked" "1 skill(s) clean" "$SCRIPT" --all "$A"
make_skill "$A/broken-skill" "$GOOD_FM" "See references/nonexistent.md."
assert_exit1 "--all exits 1 when any skill fails" "$SCRIPT" --all "$A"
assert_output_contains "--all names the failing skill" "broken-skill" "$SCRIPT" --all "$A"
assert_output_contains "--all shows why" "referenced file missing on disk" "$SCRIPT" --all "$A"
mkdir -p "$SCRATCH/empty-root"
assert_exit1 "--all exits 1 when it finds no skill at all" "$SCRIPT" --all "$SCRATCH/empty-root"

# ── Cleanup ───────────────────────────────────────────────────────────────────
rm -rf "$SCRATCH"

echo ""
echo "Results: $PASS passed, $FAIL failed"
[[ "$FAIL" -eq 0 ]]
