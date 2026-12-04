#!/bin/bash
# preflight-tools.sh — SessionStart hook
# Purpose: every other check is a Python program. Without python3 (3.8 or newer)
#          each one fails without blocking anything, so say once that they are
#          off. Bash built-ins only, so it works when little else does.
# Scope:   only in a project that holds a product. The root rule repeats
#          scripts/sdlc_project.py (nearest .git, else nearest product): change
#          both together.
# Contract: reads nothing from stdin; JSON on stdout. Never blocks.
set -uo pipefail

quiet() { echo '{"continue": true}'; exit 0; }

python3 -c 'import sys; sys.exit(sys.version_info < (3, 8))' >/dev/null 2>&1 && quiet

holds_product() {
  local manifest
  for manifest in "$1"/artifacts/*/_manifest.json; do
    [ -f "$manifest" ] && return 0
  done
  return 1
}

# nearest <test> <folder> — the first folder at or above <folder> passing <test>
nearest() {
  local dir="$2"
  while [ -n "$dir" ]; do
    "$1" "$dir" && { ROOT="$dir"; return 0; }
    dir="${dir%/*}"
  done
  return 1
}
holds_git() { [ -e "$1/.git" ]; }

START="${CLAUDE_PROJECT_DIR:-$PWD}"
case "$START" in /*) ;; *) START="$PWD/$START" ;; esac
ROOT="$START"
nearest holds_git "$START" || nearest holds_product "$START"
holds_product "$ROOT" || quiet

MSG="SDLC Artifact Factory: python3 (3.8 or newer) was not found, so this plugin's checks are OFF in this project: artifact frontmatter, component names, test-first (TDD), the phase gate, terminology warnings and the artifact register. Install python3, then start a new session."
echo "{\"continue\": true, \"systemMessage\": \"$MSG\", \"hookSpecificOutput\": {\"hookEventName\": \"SessionStart\", \"additionalContext\": \"$MSG\"}}"
