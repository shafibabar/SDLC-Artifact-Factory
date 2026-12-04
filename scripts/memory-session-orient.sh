#!/bin/bash
# memory-session-orient.sh — SessionStart hook
# Purpose: surface a cheap, always-on orientation layer at the start of
#          every session -- level-0 abstracts only (a one-liner per node),
#          mirroring OpenViking's pre-seeded directory-level L0 vectors.
#          This is the "always available, negligible cost" half of
#          retrieval; the expensive drill-down (THINKING mode, rerank,
#          hotness) is agent-invoked via skills/memory-recall/SKILL.md,
#          matching how OpenViking-integrated agents call its MCP search
#          tool themselves rather than having every turn forced through it.
# Contract: JSON on stdin (SessionStart schema). Never blocks.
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

def done(extra=None):
    print(json.dumps(extra or {"continue": True}))
    sys.exit(0)

os.environ["SDLC_MEMORY_REPO_ROOT"] = str(root)
sys.path.insert(0, mem_dir)

# Orientation is read-only: in a repo with no index yet there is nothing to
# show, and creating .sdlc-memory/ here (before any .gitignore) was #1258.
if not memory_allowed(root) or not (root / ".sdlc-memory" / "index.db").exists():
    done()

try:
    import store
    conn = store.connect()
    rows = conn.execute(
        "SELECT uri, abstract FROM contexts WHERE level = 0 AND is_leaf = 0 "
        "ORDER BY updated_at DESC LIMIT 20"
    ).fetchall()
except Exception:
    done()

if not rows:
    done()

lines = [f"- {r['uri']}: {r['abstract']}" for r in rows]
text = (
    "SDLC memory engine is active for this repo (.sdlc-memory/, no external service). "
    "Directory-level orientation (abstracts only):\n" + "\n".join(lines) +
    "\n\nBefore reading raw artifacts/research/skills for anything non-trivial, search first: "
    "python3 " + mem_dir + "/retrieve.py --mode thinking \"<query>\" "
    "(see skills/memory-recall). If this list looks empty or stale, run "
    "python3 " + mem_dir + "/ingest.py --all."
)
done({"hookSpecificOutput": {"hookEventName": "SessionStart", "additionalContext": text}})
PYEOF
