#!/bin/bash
# memory-prompt-recall.sh — UserPromptSubmit hook
# Purpose: the always-on, cheap half of OpenViking-style retrieval, run
#          once per turn: intent-analyze the prompt into a few short
#          queries (scripts/memory/intent.py, local-Ollama-or-fallback),
#          run QUICK-mode hybrid search (no tree walk, no rerank -- see
#          scripts/memory/retrieve.py's quick_search), and inject the
#          resulting abstracts as additionalContext. Deep THINKING-mode
#          drill-down stays agent-invoked (skills/memory-recall/SKILL.md),
#          matching how an OpenViking-integrated agent calls its search
#          tool itself rather than every turn paying for a full tree walk.
# Contract: JSON on stdin (UserPromptSubmit schema, includes "prompt").
#           Never blocks. Acts only where an index already exists.
set -uo pipefail

SDLC_SCRIPTS="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN_ROOT="${CLAUDE_PLUGIN_ROOT:-$(dirname "$SDLC_SCRIPTS")}"
MEM="$PLUGIN_ROOT/scripts/memory"
export SDLC_SCRIPTS

# The program is read from fd 3 so the event stays on stdin (an argument is
# capped at 128 KB on Linux).
exec python3 /dev/fd/3 "$MEM" 3<<'PYEOF'
import json, os, sys
sys.dont_write_bytecode = True
sys.path.insert(0, os.environ["SDLC_SCRIPTS"])
from sdlc_project import find_project_root, memory_allowed, read_event

payload = read_event()
mem_dir = sys.argv[1]
root = find_project_root(payload.get("cwd") or ".")
prompt = payload.get("prompt", "") or ""

def done(extra=None):
    print(json.dumps(extra or {"continue": True}))
    sys.exit(0)

if not prompt.strip():
    done()

# Recall only reads what is already there: it never creates the folder or the
# index, and stays silent in a project with no product and no .sdlc-memory/.
if not memory_allowed(root) or not (root / ".sdlc-memory" / "index.db").exists():
    done()

os.environ["SDLC_MEMORY_REPO_ROOT"] = str(root)
sys.path.insert(0, mem_dir)

try:
    import store
    from common import load_config
    from models import Embedder
    from retrieve import quick_search
    from intent import build_query_plan
    from datetime import datetime, timezone
except Exception:
    done()

try:
    conn = store.connect()
    cfg = load_config()
    embedder = Embedder()
    plan = build_query_plan(prompt)[:5]

    merged = {}
    for q in plan:
        level = None
        if q.get("context_type") == "skill":
            level = None  # skills are indexed like any other leaf; no level restriction needed
        results = quick_search(conn, embedder, cfg, q["query"], level, 4)
        for r in results:
            if r["uri"] not in merged or r["final_score"] > merged[r["uri"]]["final_score"]:
                merged[r["uri"]] = r

    top = sorted(merged.values(), key=lambda r: r["final_score"], reverse=True)[:8]
    if not top:
        done()

    now_iso = datetime.now(timezone.utc).isoformat()
    for r in top:
        store.touch(conn, r["uri"], now_iso)

    lines = [f"- {r['uri']}: {r['abstract']}" for r in top]
    text = (
        "SDLC memory -- possibly relevant context for this turn (abstracts only; call "
        f"python3 {mem_dir}/retrieve.py --mode thinking \"<refined query>\" --full to drill in):\n"
        + "\n".join(lines)
    )
    done({"hookSpecificOutput": {"hookEventName": "UserPromptSubmit", "additionalContext": text}})
except Exception:
    done()
PYEOF
