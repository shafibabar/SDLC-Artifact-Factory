#!/bin/bash
# run.sh — dispatches to the per-repo .sdlc-memory/.venv Python (where
# fastembed/sqlite-vec live, once bootstrap.sh has provisioned it) if one
# exists (installed only on request), otherwise system python3. All memory-engine hooks
# and commands should invoke scripts through this wrapper rather than
# calling python3 directly, so they transparently pick up real embeddings
# once installed without any caller needing to know the venv path.
set -uo pipefail

MEM_SCRIPTS="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="${SDLC_MEMORY_REPO_ROOT:-$(python3 -B "$MEM_SCRIPTS/../sdlc_project.py" root 2>/dev/null || pwd)}"
VENV_DIR="$REPO_ROOT/.sdlc-memory/.venv"
VENV_PY="$VENV_DIR/bin/python3"

# Only an install that finished: a half-made environment is never used.
if [ -f "$VENV_DIR/.bootstrap-ok" ] && [ -x "$VENV_PY" ]; then
  exec "$VENV_PY" "$@"
fi
exec python3 "$@"
