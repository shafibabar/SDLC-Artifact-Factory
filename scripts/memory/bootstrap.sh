#!/bin/bash
# bootstrap.sh — installs the memory engine's optional search libraries into one
# project. It runs ONLY when the user asks (/sdlc-memory-install, or by hand):
# no hook runs it (D050).
#
#   bootstrap.sh [project folder]     default: the current project
#
# Installs fastembed + sqlite-vec (about 220 MB) into <root>/.sdlc-memory/.venv:
# no global pip pollution, no shared daemon. Without them the engine uses its
# dependency-free keyword matching (see models.py), which keeps working.
#
# Refuses a project that holds no product and has no .sdlc-memory/.
# A failed or interrupted install is recorded in .sdlc-memory/.bootstrap-failed
# and its half-made environment is removed; asking again starts afresh. The
# downloaded models live in the user's cache folder and are never removed here.
set -uo pipefail

SCRIPTS="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

if ! command -v python3 >/dev/null 2>&1; then
  echo "sdlc-memory: python3 not found, so nothing was installed" >&2
  exit 1
fi

START="${1:-${SDLC_MEMORY_REPO_ROOT:-$(pwd)}}"
REPO_ROOT="$(python3 -B "$SCRIPTS/sdlc_project.py" root "$START")" || exit 1
MEM_DIR="$REPO_ROOT/.sdlc-memory"
VENV_DIR="$MEM_DIR/.venv"
MARKER="$VENV_DIR/.bootstrap-ok"
FAILED_MARKER="$MEM_DIR/.bootstrap-failed"

if ! python3 -B "$SCRIPTS/sdlc_project.py" memory "$REPO_ROOT"; then
  echo "sdlc-memory: $REPO_ROOT holds no product (artifacts/<product>/_manifest.json) and has no .sdlc-memory/, so nothing was installed. Run /sdlc-start first." >&2
  exit 1
fi

if [ -f "$MARKER" ]; then
  echo "sdlc-memory: already installed in $VENV_DIR"
  exit 0
fi

if [ -f "$MEM_DIR/.skip-install" ]; then
  echo "sdlc-memory: $MEM_DIR/.skip-install is present, so nothing was installed. Delete it and ask again." >&2
  exit 1
fi

# .sdlc-memory/tree/ is the memory and is meant to be committed; the venv and
# the index are not. The root .gitignore is edited only in a product (this
# writes the same marker and entries as common.ensure_memory_dir).
mkdir -p "$MEM_DIR" || exit 1
GITIGNORE="$REPO_ROOT/.gitignore"
MARKER_LINE="# sdlc-memory (added by SDLC-Artifact-Factory's memory engine)"
has_product=0
for manifest in "$REPO_ROOT"/artifacts/*/_manifest.json; do
  [ -f "$manifest" ] && has_product=1
done
if [ "$has_product" -eq 1 ] && ! grep -qF "$MARKER_LINE" "$GITIGNORE" 2>/dev/null; then
  {
    [ -s "$GITIGNORE" ] && echo ""
    echo "$MARKER_LINE"
    echo ".sdlc-memory/.venv/"
    echo ".sdlc-memory/index.db"
  } >> "$GITIGNORE"
fi

INSTALLED=0
record() { echo "$(date +%s) $1" > "$FAILED_MARKER"; }
cleanup() {
  [ "$INSTALLED" -eq 1 ] && return 0
  rm -rf "$VENV_DIR"
}

rm -rf "$VENV_DIR"   # left over from an install that was killed outright
record "install started and did not finish"
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM HUP

give_up() {
  record "$1"
  echo "sdlc-memory: $1. Nothing was left half-installed; keyword search is used. Ask again to retry." >&2
  exit 1
}

python3 -m venv "$VENV_DIR" || give_up "could not create a Python environment (on Ubuntu: install python3-venv)"
# The environment ignores itself, wherever the root .gitignore was not edited.
echo '*' > "$VENV_DIR/.gitignore"
"$VENV_DIR/bin/pip" install --quiet --upgrade pip >/dev/null 2>&1
"$VENV_DIR/bin/pip" install --quiet fastembed sqlite-vec >/dev/null 2>&1 \
  || give_up "dependency install failed (offline?)"

touch "$MARKER"
INSTALLED=1
rm -f "$FAILED_MARKER"
echo "sdlc-memory: installed $(du -sh "$VENV_DIR" 2>/dev/null | cut -f1) into $VENV_DIR"
echo "sdlc-memory: the search models are downloaded on first use into your user cache folder (~/.cache/sdlc-artifact-factory/models)."
echo "sdlc-memory: to remove it: rm -rf '$VENV_DIR'. Re-index existing files with ingest.py --all."
