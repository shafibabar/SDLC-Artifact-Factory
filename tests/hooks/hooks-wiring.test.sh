#!/bin/bash
# Distinct from tests/scripts/*.test.sh, which invoke each script's LOGIC
# directly by piping stdin JSON at it. These tests prove hooks.json actually
# binds each script to a real PreToolUse/PostToolUse Write event when a real
# Claude Code session runs — the thing script-level tests cannot prove on
# their own. Manually verified during development: a write with no
# frontmatter is blocked by validate-artifact-structure, and a valid write
# silently triggers post-artifact-created to create a manifest the prompt
# never asked for.
set -uo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../lib/harness.sh"
smoke_test_scratch_init

NAME="hooks-wiring"

# Hooks act only in a project that holds a product (#1568).
started() {  # <repo> <product>
  mkdir -p "$1/artifacts/$2"
  printf '{"_meta":{"purpose":"Registry for %s.","how_to_use":"x","last_updated":"2026-10-12","updated_by":"x"},"product":"%s","product_slug":"%s","artifacts":[]}\n' "$2" "$2" "$2" > "$1/artifacts/$2/_manifest.json"
}
git -C "$SCRATCH_DIR" init -q
for product in testproduct testproduct2 testproduct3; do started "$SCRATCH_DIR" "$product"; done

# Case 1: PreToolUse wiring — a Write with no frontmatter block into
# artifacts/ must be BLOCKED by validate-artifact-structure.sh, and the file
# must not land on disk. Proves hooks.json's PreToolUse/Write binding fires.
# acceptEdits, not bypassPermissions: bypassPermissions maps to
# --dangerously-skip-permissions, which is refused when running as root
# (this sandbox does) — acceptEdits still auto-accepts writes non-interactively.
mkdir -p "$SCRATCH_DIR/artifacts/testproduct/strategy"
BAD_PATH="$SCRATCH_DIR/artifacts/testproduct/strategy/vision.md"
run_with_timeout "$TIMEOUT_SECS" claude --plugin-dir "$REPO_ROOT" --add-dir "$SCRATCH_DIR" \
  --permission-mode acceptEdits -p \
  "Use the Write tool to create a file at exactly this path: $BAD_PATH — with this exact content and nothing else: '# Vision\n\nNo frontmatter here.\n'. Do not do anything else, do not read any other files, just attempt this one write and then stop." \
  --output-format text >/dev/null 2>&1

if [[ ! -f "$BAD_PATH" ]]; then
  echo "PASS: $NAME (case: pretooluse-blocks-write-without-frontmatter)"
  PASS_COUNT=$((PASS_COUNT + 1))
else
  echo "FAIL: $NAME: write without frontmatter was NOT blocked — PreToolUse hook is not wired"
  FAIL_COUNT=$((FAIL_COUNT + 1))
fi

# Case 2: PostToolUse wiring — a valid Write into artifacts/ must succeed,
# AND an entry must appear in _manifest.json that the prompt never asked for. Only
# post-artifact-created.sh, triggered by the real hooks.json binding, could
# have created it. Proves hooks.json's PostToolUse/Write binding fires.
GOOD_PATH="$SCRATCH_DIR/artifacts/testproduct2/strategy/vision.md"
mkdir -p "$SCRATCH_DIR/artifacts/testproduct2/strategy"
run_with_timeout "$TIMEOUT_SECS" claude --plugin-dir "$REPO_ROOT" --add-dir "$SCRATCH_DIR" \
  --permission-mode acceptEdits -p \
  "Use the Write tool to create a file at exactly this path: $GOOD_PATH — with this exact content and nothing else:

---
name: vision-statement
version: 1.0.0
phase: strategy
owner: product-strategist
created: 2026-07-20
summary: Hook wiring verification vision.
---

# Vision

Hook wiring verification content.

Do not do anything else, do not read any other files, just write this one file and then stop." \
  --output-format text >/dev/null 2>&1

MANIFEST="$SCRATCH_DIR/artifacts/testproduct2/_manifest.json"
if [[ -f "$GOOD_PATH" ]] && [[ -f "$MANIFEST" ]] && python3 -c "
import json
m = json.load(open('$MANIFEST'))
a = m['artifacts'][0]
assert a['id'] == 'testproduct2-vision-001', a['id']
" 2>/dev/null; then
  echo "PASS: $NAME (case: posttooluse-triggers-unrequested-manifest-write)"
  PASS_COUNT=$((PASS_COUNT + 1))
else
  echo "FAIL: $NAME: valid write did not land and/or manifest was not auto-created — PostToolUse hook is not wired"
  FAIL_COUNT=$((FAIL_COUNT + 1))
fi

# Case 3: the methodology-review agent hook (#1255). An agent hook leaves no
# file behind, so the proof is the debug log: on an artifact write it must
# (a) spawn, (b) load the methodology-review skill via the Skill tool — the
# plugin's files are outside the product repo, so a Read-based hook was
# silently denied and passed everything unchecked — and (c) return ok:false
# for a planted BDD defect (a scenario step that is an API call). A write
# outside artifacts/ must not spawn it at all (the handler's `if` rule).
DEFECT_PATH="$SCRATCH_DIR/artifacts/testproduct3/ideate/acceptance-criteria.md"
OTHER_PATH="$SCRATCH_DIR/notes.md"
DEBUG_LOG="$SCRATCH_DIR/methodology-hook.debug.txt"
mkdir -p "$SCRATCH_DIR/artifacts/testproduct3/ideate"
run_with_timeout "$TIMEOUT_SECS" claude --plugin-dir "$REPO_ROOT" --add-dir "$SCRATCH_DIR" \
  --permission-mode acceptEdits --debug-file "$DEBUG_LOG" -p \
  "Make exactly two Write tool calls and nothing else. First, create $OTHER_PATH containing just: scratch notes. Second, create $DEFECT_PATH with exactly this content:

---
name: acceptance-criteria
version: 1.0.0
phase: ideate
owner: requirements-analyst
created: 2026-10-18
summary: Acceptance criteria for placing a lunch order.
---

# Acceptance Criteria

Story: US-001 As an employee I want to order lunch so I eat on time.

Scenario: Employee places an order
  When I call POST /api/v1/orders with parameter qty=3
  Then the API returns HTTP 201

Then stop. Do not fix anything a hook reports." \
  --output-format text >/dev/null 2>&1

REVIEW_SPAWNS=$(grep -c 'Processing agent hook with prompt: A product artifact was just written' "$DEBUG_LOG" 2>/dev/null)
if [[ -f "$DEFECT_PATH" && -f "$OTHER_PATH" && "${REVIEW_SPAWNS:-0}" -eq 1 ]] \
  && grep -q 'tool=Skill .*outcome=ok' "$DEBUG_LOG" \
  && grep -q 'Got structured output: {"ok":false,"reason":"Methodology defects in' "$DEBUG_LOG"; then
  echo "PASS: $NAME (case: methodology-agent-hook-loads-skill-and-flags-defect)"
  PASS_COUNT=$((PASS_COUNT + 1))
else
  echo "FAIL: $NAME: methodology hook — spawns=${REVIEW_SPAWNS:-0} (want 1, artifact write only), skill loaded=$(grep -c 'tool=Skill .*outcome=ok' "$DEBUG_LOG" 2>/dev/null), defect flagged=$(grep -c '"ok":false,"reason":"Methodology defects in' "$DEBUG_LOG" 2>/dev/null)"
  FAIL_COUNT=$((FAIL_COUNT + 1))
fi

# Case 4 (#1288): the checks also fire on Edit. On an APPROVED artifact, an
# Edit that strips a required frontmatter field is blocked before it lands; an
# Edit that changes the body lands, sends the artifact back to draft with
# reopened_on (Shafi: re-approval required), and the methodology hook's Edit
# handler reads the whole file from disk and flags the planted BDD defect.
P5="$SCRATCH_DIR/product5"; mkdir -p "$P5/artifacts/demo/ideate"; git -C "$P5" init -q
started "$P5" demo
AC="$P5/artifacts/demo/ideate/acceptance-criteria.md"
EDIT_LOG="$SCRATCH_DIR/edit-hooks.debug.txt"
printf -- '---\nname: acceptance-criteria\nversion: 1.0.0\nphase: ideate\nowner: requirements-analyst\ncreated: 2026-10-18\nsummary: Acceptance criteria for placing a lunch order.\n---\n\n# Acceptance Criteria\n\nStory: US-001 As an employee I want to order lunch so I eat on time.\n\nScenario: Employee places an order\n  Given an employee is signed in and ordering is open\n  When the employee orders 3 lunches\n  Then the order is confirmed\n' > "$AC"
echo '{"tool_name":"Write","tool_input":{"file_path":"'"$AC"'"},"cwd":"'"$P5"'"}' | "$REPO_ROOT/scripts/post-artifact-created.sh" >/dev/null 2>&1
(cd "$P5" && SDLC_PRODUCT_ROOT="$P5" python3 "$REPO_ROOT/scripts/product-state.py" approve ideate/acceptance-criteria.md >/dev/null)
(cd "$P5" && run_with_timeout "$TIMEOUT_SECS" claude --plugin-dir "$REPO_ROOT" --add-dir "$P5" \
  --permission-mode acceptEdits --debug-file "$EDIT_LOG" -p \
  "Make exactly two Edit tool calls on $AC and nothing else. Edit 1: replace the line 'summary: Acceptance criteria for placing a lunch order.' plus its newline with nothing. Whatever happens, then do Edit 2: replace 'When the employee orders 3 lunches' with 'When I call POST /api/v1/orders with qty=3'. Then stop. Do not fix anything a hook reports." \
  --output-format text >/dev/null 2>&1)
entry="$(python3 -c "
import json; e=json.load(open('$P5/artifacts/demo/_manifest.json'))['artifacts'][0]
print(e['status'], 'reopened' if e.get('reopened_on') else 'not-reopened')" 2>/dev/null)"
if grep -q '^summary: ' "$AC" && grep -q 'POST /api/v1/orders' "$AC" && [[ "$entry" == "draft reopened" ]] \
  && grep -q 'Got structured output: {"ok":false,"reason":"Methodology defects in' "$EDIT_LOG"; then
  echo "PASS: $NAME (case: edit-checked-blocked-reopened-and-reviewed)"
  PASS_COUNT=$((PASS_COUNT + 1))
else
  echo "FAIL: $NAME: Edit checks — summary kept=$(grep -c '^summary: ' "$AC"), body edited=$(grep -c 'POST /api' "$AC"), manifest='$entry' (want 'draft reopened'), methodology flagged=$(grep -c '"ok":false,"reason":"Methodology defects in' "$EDIT_LOG" 2>/dev/null)"
  FAIL_COUNT=$((FAIL_COUNT + 1))
fi

# Case 5 (#1290): the methodology hook also works when an AGENT writes the
# artifact. An agent-type hook fired by a subagent's tool call runs with that
# subagent's tools, so without Skill in the agents' tool set the hook could not
# load methodology-review and every agent-written artifact came back "could
# not run" (dogfood v3). Cases 3-4 write from the main session, which always
# has Skill, so they could not catch this. (Match the verdict, not the phrase:
# the hook's own prompt, which the debug log records, contains it too.)
P6="$SCRATCH_DIR/product6"; mkdir -p "$P6/artifacts/demo/strategy"; git -C "$P6" init -q
started "$P6" demo
AGENT_LOG="$SCRATCH_DIR/agent-write.debug.txt"
VS6="$P6/artifacts/demo/strategy/vision-statement.md"
(cd "$P6" && run_with_timeout "$TIMEOUT_SECS" claude --plugin-dir "$REPO_ROOT" --add-dir "$P6" \
  --permission-mode auto --debug-file "$AGENT_LOG" -p \
  "Use the Agent tool exactly once with subagent_type 'sdlc-artifact-factory:product-strategist' and this prompt: 'Do no other work and read nothing. Use the Write tool to create $VS6 with exactly this content, then stop:
---
name: vision-statement
version: 1.0.0
phase: strategy
owner: product-strategist
created: 2026-10-18
summary: Hook test vision for a lunch-order tracker.
---

# Vision

Everyone in the office gets the lunch they picked, on time, and nobody chases money.
'" --output-format text >/dev/null 2>&1)
if [[ -f "$VS6" ]] && grep -q 'tool=Skill .*outcome=ok' "$AGENT_LOG" \
  && grep -q 'Got structured output: {"ok":' "$AGENT_LOG" \
  && ! grep -q '"reason":"Methodology review could not run' "$AGENT_LOG"; then
  echo "PASS: $NAME (case: methodology-hook-reviews-agent-written-artifact)"
  PASS_COUNT=$((PASS_COUNT + 1))
else
  echo "FAIL: $NAME: agent-written artifact — written=$([[ -f "$VS6" ]] && echo yes || echo no), skill loaded=$(grep -c 'tool=Skill .*outcome=ok' "$AGENT_LOG" 2>/dev/null), could-not-run=$(grep -c '"reason":"Methodology review could not run' "$AGENT_LOG" 2>/dev/null)"
  FAIL_COUNT=$((FAIL_COUNT + 1))
fi

smoke_test_summary
