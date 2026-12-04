#!/bin/bash
# Contract for #1568 (P09-2, P11-13, D050 item 4):
#   - nothing creates .sdlc-memory/, edits .gitignore or installs in a project
#     with no product; memory keeps working where .sdlc-memory/ already exists;
#   - no hook installs dependencies: only an explicit request does;
#   - a failed or interrupted install is recorded, its half-made folder removed,
#     and the downloaded models are kept.
# The real install never runs: a stub python3 stands in for `-m venv` and pip.
set -uo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../lib/harness.sh"
smoke_test_scratch_init

MEM="$REPO_ROOT/scripts/memory"
ok()  { _pass "memory-install-on-request ($1)"; }
bad() { _fail "memory-install-on-request ($1)" "${2:-}"; }

REAL_PY="$(command -v python3)"
STUB="$SCRATCH_DIR/stub"; mkdir -p "$STUB"
cat > "$STUB/python3" <<STUBPY
#!/bin/bash
if [[ "\${1:-}" == "-m" && "\${2:-}" == "venv" ]]; then
  echo venv >> "$SCRATCH_DIR/stub.log"
  mkdir -p "\$3/bin"
  [[ "\${STUB_VENV:-ok}" == fail ]] && exit 1
  printf '#!/bin/bash\necho pip >> "$SCRATCH_DIR/stub.log"\n[[ "\${STUB_PIP:-ok}" == sleep ]] && sleep 30\n[[ "\${STUB_PIP:-ok}" == fail ]] && exit 1\nexit 0\n' > "\$3/bin/pip"
  chmod +x "\$3/bin/pip"
  exit 0
fi
exec "$REAL_PY" "\$@"
STUBPY
chmod +x "$STUB/python3"
install() { PATH="$STUB:$PATH" bash "$MEM/bootstrap.sh" "$1" 2>&1; }
product() { mkdir -p "$1/artifacts/lunch"; echo '{"product_slug":"lunch","artifacts":[]}' > "$1/artifacts/lunch/_manifest.json"; git -C "$1" init -q; }

# 1. No hook installs anything.
if python3 -c "
import json, re
text = json.dumps(json.load(open('$REPO_ROOT/hooks/hooks.json'))['hooks'])
assert 'bootstrap' not in text, 'a hook still runs the installer'
" 2>/dev/null; then ok "no hook runs the installer"; else bad "no hook runs the installer"; fi

# 2. An unrelated repo: every memory entry point leaves it untouched.
U="$SCRATCH_DIR/unrelated"; mkdir -p "$U/skills/x" "$U/src"; git -C "$U" init -q
printf 'node_modules/\n' > "$U/.gitignore"; echo 'notes' > "$U/skills/x/SKILL.md"
printf '{"cwd":"%s","prompt":"fix the billing bug","tool_input":{"file_path":"%s"}}' "$U" "$U/skills/x/SKILL.md" > "$SCRATCH_DIR/ev.json"
for h in memory-prompt-recall memory-session-orient post-artifact-created; do
  CLAUDE_PLUGIN_ROOT="$REPO_ROOT" bash "$REPO_ROOT/scripts/$h.sh" < "$SCRATCH_DIR/ev.json" >/dev/null 2>&1
done
sleep_for=0; while [[ $sleep_for -lt 20 && ! -e "$U/.sdlc-memory" ]]; do python3 -c 'import time; time.sleep(0.1)'; sleep_for=$((sleep_for + 1)); done
(cd "$U" && python3 "$MEM/ingest.py" skills/x/SKILL.md >/dev/null 2>&1; python3 "$MEM/retrieve.py" "billing" >/dev/null 2>&1; python3 "$MEM/self_status.py" decisions >/dev/null 2>&1)
out="$(install "$U")"; rc=$?
if [[ ! -e "$U/.sdlc-memory" && "$(cat "$U/.gitignore")" == "node_modules/" && ! -f "$SCRATCH_DIR/stub.log" ]]; then
  ok "unrelated repo: no memory folder, no .gitignore edit, no install"
else
  bad "unrelated repo: no memory folder, no .gitignore edit, no install" "$(ls -A "$U"); $(cat "$U/.gitignore")"
fi
[[ $rc -ne 0 && "$out" == *"no product"* ]] && ok "an install request there is refused, with the reason" || bad "an install request there is refused, with the reason" "rc=$rc $out"
out="$(cd "$U" && python3 "$MEM/retrieve.py" "billing" 2>&1)"; rc=$?
[[ $rc -eq 0 && "$out" == *'"results": []'* ]] && ok "a search there answers empty rather than failing" || bad "a search there answers empty rather than failing" "$out"

# 3. A project that already has .sdlc-memory/ but no product keeps memory, and
#    its .gitignore is not edited.
E="$SCRATCH_DIR/existing"; mkdir -p "$E/.sdlc-memory/tree/self/decisions"; git -C "$E" init -q
echo '# D001: Keep chi' > "$E/.sdlc-memory/tree/self/decisions/D001.md"
(cd "$E" && python3 "$MEM/ingest.py" .sdlc-memory/tree/self/decisions/D001.md >/dev/null 2>&1)
printf '{"cwd":"%s","prompt":"chi router decision"}' "$E" > "$SCRATCH_DIR/ev.json"
out="$(bash "$REPO_ROOT/scripts/memory-prompt-recall.sh" < "$SCRATCH_DIR/ev.json")"
[[ -f "$E/.sdlc-memory/index.db" && "$out" == *"sdlc://self/decisions/D001"* && ! -e "$E/.gitignore" ]] \
  && ok "existing memory keeps working without a product, no .gitignore edit" || bad "existing memory keeps working without a product, no .gitignore edit" "$out"

# 4. Recall never creates an index.
F="$SCRATCH_DIR/fresh"; mkdir -p "$F"; product "$F"
printf '{"cwd":"%s","prompt":"hello"}' "$F" > "$SCRATCH_DIR/ev.json"
bash "$REPO_ROOT/scripts/memory-prompt-recall.sh" < "$SCRATCH_DIR/ev.json" >/dev/null 2>&1
[[ ! -e "$F/.sdlc-memory" && ! -e "$F/.gitignore" ]] && ok "recall in a product with no index creates nothing" || bad "recall in a product with no index creates nothing" "$(ls -A "$F")"

# 5. A request in a product installs, and is not committed to git.
I="$SCRATCH_DIR/install"; mkdir -p "$I"; product "$I"; rm -f "$SCRATCH_DIR/stub.log"
out="$(install "$I")"; rc=$?
[[ $rc -eq 0 && -f "$I/.sdlc-memory/.venv/.bootstrap-ok" && ! -e "$I/.sdlc-memory/.bootstrap-failed" && "$out" == *"installed"*"rm -rf"* ]] \
  && grep -qx '.sdlc-memory/.venv/' "$I/.gitignore" \
  && ok "an explicit request installs and says how to remove it" || bad "an explicit request installs and says how to remove it" "rc=$rc $out"

# 6. Failed venv creation and failed pip: recorded, half-made folder removed,
#    and a later request retries at once.
for mode in venv pip; do
  D="$SCRATCH_DIR/fail-$mode"; mkdir -p "$D/.sdlc-memory/models"; product "$D"; touch "$D/.sdlc-memory/models/keep"
  if [[ $mode == venv ]]; then out="$(STUB_VENV=fail install "$D")"; rc=$?; else out="$(STUB_PIP=fail install "$D")"; rc=$?; fi
  [[ $rc -ne 0 && ! -e "$D/.sdlc-memory/.venv" && -s "$D/.sdlc-memory/.bootstrap-failed" && -f "$D/.sdlc-memory/models/keep" ]] \
    && ok "failed $mode: recorded, folder removed, model cache kept" || bad "failed $mode: recorded, folder removed, model cache kept" "rc=$rc $out $(ls -A "$D/.sdlc-memory")"
  out="$(install "$D")"; rc=$?
  [[ $rc -eq 0 && -f "$D/.sdlc-memory/.venv/.bootstrap-ok" ]] && ok "failed $mode: asking again retries" || bad "failed $mode: asking again retries" "rc=$rc $out"
done

# 7. Interrupted (terminated, as by a time limit): recorded and cleaned up.
K="$SCRATCH_DIR/killed"; mkdir -p "$K"; product "$K"
STUB_PIP=sleep PATH="$STUB:$PATH" python3 - "$MEM/bootstrap.sh" "$K" <<'PY'
import os, signal, subprocess, sys, time
p = subprocess.Popen(["bash", sys.argv[1], sys.argv[2]], start_new_session=True,
                     stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
for _ in range(100):
    if os.path.exists(os.path.join(sys.argv[2], ".sdlc-memory", ".venv", "bin", "pip")):
        break
    time.sleep(0.1)
time.sleep(0.3)
os.killpg(p.pid, signal.SIGTERM)
p.wait(timeout=20)
PY
[[ ! -e "$K/.sdlc-memory/.venv" && -s "$K/.sdlc-memory/.bootstrap-failed" ]] \
  && ok "interrupted: recorded and the half-made folder removed" || bad "interrupted: recorded and the half-made folder removed" "$(ls -A "$K/.sdlc-memory" 2>&1)"

# 8. Killed outright (no chance to clean up): the next request rebuilds.
H="$SCRATCH_DIR/halfmade"; mkdir -p "$H/.sdlc-memory/.venv/bin"; product "$H"; touch "$H/.sdlc-memory/.venv/stale"
out="$(install "$H")"; rc=$?
[[ $rc -eq 0 && ! -e "$H/.sdlc-memory/.venv/stale" && -f "$H/.sdlc-memory/.venv/.bootstrap-ok" ]] \
  && ok "a half-made folder left behind is rebuilt" || bad "a half-made folder left behind is rebuilt" "rc=$rc $out"

# 9. A half-made environment is never used to run the engine.
V="$SCRATCH_DIR/unready"; mkdir -p "$V/.sdlc-memory/.venv/bin"; product "$V"
printf '#!/bin/bash\necho HALF-MADE\n' > "$V/.sdlc-memory/.venv/bin/python3"; chmod +x "$V/.sdlc-memory/.venv/bin/python3"
out="$(cd "$V" && bash "$MEM/run.sh" -c 'print("system")' 2>&1)"
[[ "$out" == system ]] && ok "run.sh ignores an environment that never finished installing" || bad "run.sh ignores an environment that never finished installing" "$out"

# 10. Models are cached somewhere a reboot does not clear.
FAKE="$SCRATCH_DIR/fake/fastembed"; mkdir -p "$FAKE/rerank"; touch "$FAKE/rerank/__init__.py"
printf 'class TextEmbedding:\n    def __init__(self, model_name=None, cache_dir=None):\n        print("CACHE", cache_dir)\n    def embed(self, t):\n        return iter([[0.0]])\n' > "$FAKE/__init__.py"
out="$(cd "$I" && PYTHONPATH="$SCRATCH_DIR/fake" XDG_CACHE_HOME="$SCRATCH_DIR/xdg" FASTEMBED_CACHE_PATH= python3 -c "
import sys; sys.path.insert(0, '$MEM')
from models import Embedder; Embedder().embed('x')" 2>&1)"
[[ "$out" == "CACHE $SCRATCH_DIR/xdg/sdlc-artifact-factory/models" ]] && ok "models are cached in the user's cache folder" || bad "models are cached in the user's cache folder" "$out"

# 11. The request is a command only the user can start.
CMD="$REPO_ROOT/commands/sdlc-memory-install.md"
[[ -f "$CMD" ]] && grep -qx 'disable-model-invocation: true' "$CMD" && grep -q '"${CLAUDE_PLUGIN_ROOT}/scripts/memory/bootstrap.sh"' "$CMD" \
  && ok "/sdlc-memory-install requests it, user-started only" || bad "/sdlc-memory-install requests it, user-started only"

smoke_test_summary
