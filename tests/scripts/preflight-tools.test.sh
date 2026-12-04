#!/bin/bash
# Contract for #1568 (P11-8): without python3 the plugin's checks cannot run.
# The session-start preflight says so once, in a product only, using Bash alone.
set -uo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../lib/harness.sh"
smoke_test_scratch_init

SH="$REPO_ROOT/scripts/preflight-tools.sh"
NOTOOLS="$SCRATCH_DIR/empty-path"; mkdir -p "$NOTOOLS"
P="$SCRATCH_DIR/pro duct"; mkdir -p "$P/artifacts/lunch" "$P/sub"; echo '{}' > "$P/artifacts/lunch/_manifest.json"
U="$SCRATCH_DIR/unrelated"; mkdir -p "$U"; git -C "$U" init -q
run() { echo '{}' | env PATH="$1" CLAUDE_PROJECT_DIR="$2" /bin/bash "$SH" 2>&1; }
ok()  { _pass "preflight-tools ($1)"; }
bad() { _fail "preflight-tools ($1)" "${2:-}"; }

out="$(run "$NOTOOLS" "$P")"; rc=$?
if [[ $rc -eq 0 ]] && python3 -c '
import json, sys
d = json.loads(sys.argv[1])
assert "python3" in d["systemMessage"] and "OFF" in d["systemMessage"]
assert d["hookSpecificOutput"]["hookEventName"] == "SessionStart"
assert "python3" in d["hookSpecificOutput"]["additionalContext"]
' "$out" 2>/dev/null; then ok "product without python3 is told the checks are off"; else bad "product without python3 is told the checks are off" "rc=$rc $out"; fi
out="$(run "$NOTOOLS" "$P/sub")"
[[ "$out" == *systemMessage* ]] && ok "the same from a subfolder" || bad "the same from a subfolder" "$out"
out="$(run "$NOTOOLS" "$U")"; rc=$?
[[ $rc -eq 0 && "$out" == '{"continue": true}' ]] && ok "an unrelated repo hears nothing" || bad "an unrelated repo hears nothing" "rc=$rc $out"
out="$(run "$PATH" "$P")"
[[ "$out" == '{"continue": true}' ]] && ok "nothing to say when python3 is present" || bad "nothing to say when python3 is present" "$out"
OLD="$SCRATCH_DIR/old-python"; mkdir -p "$OLD"; printf '#!/bin/bash\nexit 1\n' > "$OLD/python3"; chmod +x "$OLD/python3"
out="$(run "$OLD" "$P")"
[[ "$out" == *systemMessage* ]] && ok "an unusable python3 is reported too" || bad "an unusable python3 is reported too" "$out"
if python3 -c "
import json
h = json.load(open('$REPO_ROOT/hooks/hooks.json'))['hooks']['SessionStart']
assert any('preflight-tools.sh' in x['command'] for e in h for x in e['hooks'])
"; then ok "bound to SessionStart"; else bad "bound to SessionStart"; fi

smoke_test_summary
