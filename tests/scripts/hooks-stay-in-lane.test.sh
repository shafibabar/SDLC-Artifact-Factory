#!/bin/bash
# Contract for #1568 (P09-1, P09-6, P09-18, P09-20, P11-2, P11-7, P11-14): a
# hook acts only in a project that holds a product
# (<project root>/artifacts/*/_manifest.json), and where it does act, file size,
# a space in a path, a subfolder, or Windows line endings do not switch it off.
# No LLM call, no dependency install.
set -uo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../lib/harness.sh"
smoke_test_scratch_init

S="$REPO_ROOT/scripts"
ok()  { _pass "hooks-stay-in-lane ($1)"; }
bad() { _fail "hooks-stay-in-lane ($1)" "${2:-}"; }

# event <file> <tool> <file_path> <cwd> [content] — writes a hook event as JSON
event() {
  python3 - "$@" <<'PY'
import json, sys
out, tool, path, cwd = sys.argv[1:5]
ti = {"file_path": path}
if len(sys.argv) > 5:
    ti["content"] = sys.argv[5]
json.dump({"tool_name": tool, "tool_input": ti, "cwd": cwd}, open(out, "w"))
PY
}
hook() { CLAUDE_PLUGIN_ROOT="${HOOK_PLUGIN_ROOT-}" "$S/$1.sh" < "$2" 2>&1; }
manifest() {  # <project> [phases-json]
  mkdir -p "$1/artifacts/lunch"
  printf '{"_meta":{"purpose":"x","how_to_use":"x","last_updated":"2026-10-12","updated_by":"x"},"product":"Lunch","product_slug":"lunch","current_phase":"strategy","phases":%s,"artifacts":[]}\n' \
    "${2:-{\}}" > "$1/artifacts/lunch/_manifest.json"
}
EV="$SCRATCH_DIR/ev.json"

# ---- P09-1: an unrelated repo is left alone ---------------------------------
U="$SCRATCH_DIR/unrelated"; mkdir -p "$U/src" "$U/scripts" "$U/docs/artifacts" "$U/artifacts/linux"
git -C "$U" init -q
quiet() {  # <name> <hook> <path> [content]
  event "$EV" Write "$3" "$U" "${4:-x = 1}"
  out="$(hook "$2" "$EV")"; rc=$?
  if [[ $rc -eq 0 && "$out" != *'"deny"'* && "$out" != *additionalContext* && "$out" != *"Terminology drift"* ]]; then
    ok "unrelated repo: $1"; else bad "unrelated repo: $1" "rc=$rc $out"; fi
}
quiet "legacy source edit is not blocked"      tdd-gate "$U/src/billing.py"
quiet "script name is not blocked"             naming-convention-enforcer "$U/scripts/build_release.sh"
quiet "docs/artifacts markdown is not blocked" validate-artifact-structure "$U/docs/artifacts/notes.md" "# notes"
quiet "root artifacts/ without a product"      validate-artifact-structure "$U/artifacts/linux/notes.md" "# notes"
quiet "no terminology warning"                 terminology-drift-detector "$U/artifacts/linux/notes.md" "outbox pattern"
mkdir -p "$U/build-artifacts/linux/amd64" "$U/artifacts/linux/amd64"
for p in build-artifacts/linux/amd64/app.txt artifacts/linux/amd64/app.txt docs/artifacts/p/s/a.md; do
  event "$EV" Write "$U/$p" "$U" "x"; hook post-artifact-created "$EV" >/dev/null
done
found="$(find "$U" -name _manifest.json; ls -d "$U/.sdlc-memory" "$U/.gitignore" 2>/dev/null)"
[[ -z "$found" ]] && ok "unrelated repo: no manifest, memory folder or .gitignore" \
  || bad "unrelated repo: no manifest, memory folder or .gitignore" "$found"

# ---- P09-1: a product repo, artifacts/ only at the project root -------------
P="$SCRATCH_DIR/product"; mkdir -p "$P/docs/artifacts" "$P/src"; git -C "$P" init -q; manifest "$P"
event "$EV" Write "$P/docs/artifacts/notes.md" "$P" "# notes"
out="$(hook validate-artifact-structure "$EV")"
[[ "$out" != *'"deny"'* ]] && ok "product repo: nested artifacts/ folder is not an artifact" || bad "product repo: nested artifacts/ folder is not an artifact" "$out"
event "$EV" Write "$P/artifacts/lunch/strategy/v.md" "$P" "# notes"
out="$(hook validate-artifact-structure "$EV")"
[[ "$out" == *'"deny"'* ]] && ok "product repo: root artifact still checked" || bad "product repo: root artifact still checked" "$out"
event "$EV" Write "$P/artifacts/linux/amd64/app.txt" "$P" "x"; hook post-artifact-created "$EV" >/dev/null
[[ ! -f "$P/artifacts/linux/_manifest.json" ]] && ok "product repo: a stray folder does not become a second product" || bad "product repo: a stray folder does not become a second product"
event "$EV" Write "$SCRATCH_DIR/elsewhere/x.py" "$P" "x = 1"
out="$(hook tdd-gate "$EV")"
[[ "$out" != *'"deny"'* ]] && ok "product session: a file outside the project is left alone" || bad "product session: a file outside the project is left alone" "$out"
event "$EV" Write "$P/src/billing.py" "$U" "x = 1"
out="$(hook tdd-gate "$EV")"
[[ "$out" == *'"deny"'* ]] && ok "a product file is checked even when the session is elsewhere" || bad "a product file is checked even when the session is elsewhere" "$out"

# The review agent cannot be limited to products by its `if` rule, so its first
# step must be the same test (static check; behaviour needs a model).
if python3 -c "
import json
h = [x for e in json.load(open('$REPO_ROOT/hooks/hooks.json'))['hooks']['PostToolUse'] for x in e['hooks'] if x['type'] == 'agent']
assert len(h) == 2
for x in h:
    p = x['prompt']
    assert p.index('Step 0') < p.index('Step 1') and '_manifest.json' in p and 'Not a product artifact' in p
" 2>/dev/null; then ok "the review agent first checks for a product"; else bad "the review agent first checks for a product"; fi

# ---- P11-14 / P09-18: one project root, from any subfolder ------------------
G="$SCRATCH_DIR/mono"; mkdir -p "$G/apps/web"; git -C "$G" init -q
manifest "$G" '{"strategy":{"status":"in-progress"}}'
printf '{"tool_input":{"subagent_type":"requirements-analyst"},"cwd":"%s"}' "$G/apps/web" > "$EV"
out="$(hook pre-phase-advance "$EV")"
[[ "$out" == *'"deny"'* ]] && ok "phase gate holds from a subfolder" || bad "phase gate holds from a subfolder" "$out"
N="$SCRATCH_DIR/nogit"; mkdir -p "$N/services/api"; manifest "$N" '{"strategy":{"status":"in-progress"}}'
printf '{"tool_input":{"subagent_type":"requirements-analyst"},"cwd":"%s"}' "$N/services/api" > "$EV"
out="$(hook pre-phase-advance "$EV")"
[[ "$out" == *'"deny"'* ]] && ok "phase gate holds from a subfolder without git" || bad "phase gate holds from a subfolder without git" "$out"
out="$(cd "$N/services/api" && python3 "$S/product-state.py" status 2>&1)"
[[ "$out" == *'"product": "Lunch"'* ]] && ok "product-state.py uses the same root" || bad "product-state.py uses the same root" "$out"

# ---- P11-2: a 300 KB event reaches every hook -------------------------------
B="$SCRATCH_DIR/big"; mkdir -p "$B/artifacts/lunch/strategy" "$B/src" "$B/scripts" "$B/.sdlc-memory"
git -C "$B" init -q; manifest "$B" '{"strategy":{"status":"in-progress"}}'
big() {  # <file> <tool> <path> <head> [extra json]
  python3 - "$@" "$B" <<'PY'
import json, sys
out, tool, path, head, cwd = sys.argv[1:5] + sys.argv[-1:]
extra = json.loads(sys.argv[5]) if len(sys.argv) > 6 else {}
event = {"tool_name": tool, "cwd": cwd,
         "tool_input": {"file_path": path, "content": head + "word\n" * 70000}}
event.update(extra)
json.dump(event, open(out, "w"))
PY
}
expect() {  # <name> <hook> <substring>
  out="$(hook "$2" "$EV")"; rc=$?
  if [[ $rc -eq 0 && "$out" == *"$3"* ]]; then ok "300 KB: $1"; else bad "300 KB: $1" "rc=$rc ${out:0:200}"; fi
}
A="$B/artifacts/lunch/strategy/v.md"
big "$EV" Write "$A" "# no frontmatter, outbox pattern
"
[[ "$(wc -c < "$EV")" -gt 300000 ]] && ok "300 KB: the test event really is over 300 KB" || bad "300 KB: the test event really is over 300 KB"
expect "structure check still denies" validate-artifact-structure '"deny"'
expect "terminology check still warns" terminology-drift-detector 'Transactional Outbox'
big "$EV" Write "$B/scripts/Bad_Name.sh" ""
expect "naming check still denies" naming-convention-enforcer '"deny"'
big "$EV" Write "$B/src/big.py" ""
expect "TDD gate still denies" tdd-gate '"deny"'
python3 - "$EV" "$B" <<'PY'
import json, sys
json.dump({"cwd": sys.argv[2], "tool_input": {"subagent_type": "requirements-analyst", "prompt": "word " * 70000}}, open(sys.argv[1], "w"))
PY
expect "phase gate still denies" pre-phase-advance '"deny"'
printf '# v1\n' > "$A"
event "$EV" Write "$A" "$B" "# v1"; hook post-artifact-created "$EV" >/dev/null
(cd "$B" && SDLC_PRODUCT_ROOT="$B" python3 "$S/product-state.py" approve strategy/v.md >/dev/null)
big "$EV" Write "$A" "" "{\"tool_response\":{\"originalFile\":\"# v1\"}}"
python3 -c 'print("# v2\n" + "word\n" * 70000)' > "$A"
expect "write hook still runs" post-artifact-created '"continue": true'
status="$(python3 -c "import json; print(json.load(open('$B/artifacts/lunch/_manifest.json'))['artifacts'][0]['status'])")"
[[ "$status" == draft ]] && ok "300 KB: rewriting an approved document sends it back to draft" || bad "300 KB: rewriting an approved document sends it back to draft" "status=$status"
for h in memory-prompt-recall memory-session-orient; do
  python3 - "$EV" "$B" <<'PY'
import json, sys
json.dump({"cwd": sys.argv[2], "prompt": "lunch " * 60000, "pad": "x" * 300000}, open(sys.argv[1], "w"))
PY
  expect "$h still runs" "$h" '"continue": true'
done

# ---- P09-20: a space in the plugin path --------------------------------------
SP="$SCRATCH_DIR/plug in dir"; mkdir -p "$SP"; cp -R "$S" "$SP/scripts"
printf '{"cwd":"%s","tool_input":{},"source":"startup"}' "$U" > "$EV"
broken=""
while IFS= read -r cmd; do
  CLAUDE_PLUGIN_ROOT="$SP" /bin/sh -c "$cmd" < "$EV" >/dev/null 2>&1 || broken="$broken [$cmd]"
done < <(python3 -c "
import json
for entries in json.load(open('$REPO_ROOT/hooks/hooks.json'))['hooks'].values():
    for e in entries:
        for h in e['hooks']:
            if h['type'] == 'command': print(h['command'])")
[[ -z "$broken" ]] && ok "every hook command runs from a path with spaces" || bad "every hook command runs from a path with spaces" "$broken"

# ---- P11-7: Windows line endings ---------------------------------------------
C="$P/artifacts/lunch/strategy/crlf.md"
python3 - "$EV" "$C" "$P" <<'PY'
import json, sys
text = "---\r\nname: v\r\nversion: 1.0.0\r\nphase: strategy\r\nowner: x\r\ncreated: 2026-07-20\r\nsummary: s\r\n---\r\n\r\n# V\r\n"
json.dump({"tool_name": "Write", "tool_input": {"file_path": sys.argv[2], "content": text}, "cwd": sys.argv[3]}, open(sys.argv[1], "w"))
PY
out="$(hook validate-artifact-structure "$EV")"
[[ "$out" != *'"deny"'* ]] && ok "a document with Windows line endings has its frontmatter read" || bad "a document with Windows line endings has its frontmatter read" "$out"
mkdir -p "$(dirname "$C")"; printf 'a\r\nb\r\n' > "$C"
event "$EV" Write "$C" "$P" "a"; hook post-artifact-created "$EV" >/dev/null
(cd "$P" && SDLC_PRODUCT_ROOT="$P" python3 "$S/product-state.py" approve strategy/crlf.md >/dev/null)
python3 - "$EV" "$C" "$P" <<'PY'
import json, sys
json.dump({"tool_name": "Write", "tool_input": {"file_path": sys.argv[2]}, "tool_response": {"originalFile": "a\r\nb\r\n"}, "cwd": sys.argv[3]}, open(sys.argv[1], "w"))
PY
hook post-artifact-created "$EV" >/dev/null
status="$(python3 -c "
import json; print([a for a in json.load(open('$P/artifacts/lunch/_manifest.json'))['artifacts'] if a['path'].endswith('crlf.md')][0]['status'])")"
[[ "$status" == approved ]] && ok "an unchanged CRLF rewrite keeps its approval" || bad "an unchanged CRLF rewrite keeps its approval" "status=$status"
attr="$(git -C "$REPO_ROOT" check-attr eol -- scripts/tdd-gate.sh hooks/hooks.json 2>&1)"
[[ "$(grep -c 'eol: lf' <<<"$attr")" -eq 2 ]] && ok "the repository forces LF line endings on checkout" || bad "the repository forces LF line endings on checkout" "$attr"

# ---- P09-6: register first, index afterwards; locked registry ---------------
SLOW="$SCRATCH_DIR/slowplugin"; mkdir -p "$SLOW/scripts/memory"
printf '#!/bin/bash\nsleep 12\ntouch "%s"\n' "$SCRATCH_DIR/indexed" > "$SLOW/scripts/memory/run.sh"
L="$SCRATCH_DIR/slow"; mkdir -p "$L/artifacts/lunch/strategy"; git -C "$L" init -q; manifest "$L"
printf '# v\n' > "$L/artifacts/lunch/strategy/v.md"
event "$EV" Write "$L/artifacts/lunch/strategy/v.md" "$L" "# v"
start=$(date +%s)
out="$(HOOK_PLUGIN_ROOT="$SLOW" hook post-artifact-created "$EV")"
took=$(( $(date +%s) - start ))
n="$(python3 -c "import json; print(len(json.load(open('$L/artifacts/lunch/_manifest.json'))['artifacts']))")"
[[ $took -lt 6 && "$n" == 1 ]] && ok "a slow indexer does not delay registration" || bad "a slow indexer does not delay registration" "took ${took}s, entries=$n"

R="$SCRATCH_DIR/race"; mkdir -p "$R/artifacts/lunch/strategy"; git -C "$R" init -q
lost=""
for round in 1 2 3; do
  manifest "$R"
  for i in 1 2 3 4 5 6 7 8 9 10 11 12; do
    printf '# %s\n' "$i" > "$R/artifacts/lunch/strategy/d$i.md"
    event "$SCRATCH_DIR/ev$i.json" Write "$R/artifacts/lunch/strategy/d$i.md" "$R" "x"
  done
  for i in 1 2 3 4 5 6 7 8 9 10 11 12; do
    "$S/post-artifact-created.sh" < "$SCRATCH_DIR/ev$i.json" >/dev/null 2>&1 &
  done
  wait
  n="$(python3 -c "import json; print(len(json.load(open('$R/artifacts/lunch/_manifest.json'))['artifacts']))" 2>/dev/null || echo unreadable)"
  [[ "$n" == 12 ]] || lost="$lost round$round=$n"
done
[[ -z "$lost" ]] && ok "12 simultaneous writes register 12 documents" || bad "12 simultaneous writes register 12 documents" "$lost"

smoke_test_summary
