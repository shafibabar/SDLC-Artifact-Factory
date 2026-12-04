#!/bin/bash
# Tests scripts/classify-changes.sh, which decides how much CI a change needs
# (#1569): the gate always runs; records-only changes skip the script tests; macOS
# runs only when scripts, tests, hooks or workflow files change.
set -uo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
SCRIPT="$REPO_ROOT/scripts/classify-changes.sh"
FAILURES=0

# expect <case> <tests> <macos> <changed file...>
expect() {
  local name="$1" want="tests=$2 macos=$3" got; shift 3
  got="$(printf '%s\n' "$@" | bash "$SCRIPT" 2>/dev/null | tr '\n' ' ' | sed 's/ *$//')"
  if [[ "$got" == "$want" ]]; then echo "PASS: classify-changes ($name)"
  else echo "FAIL: classify-changes ($name): got '$got', want '$want'"; FAILURES=$((FAILURES + 1)); fi
}

expect "records only" false false CHANGELOG.md README.md CLAUDE.md sdlc-context.json \
  discovery/fresh-eyes/HANDOFF.md .sdlc-memory/tree/self/decisions/D001.md ARCHITECTURE-REVIEW-CAMPAIGN.md SETUP.md
expect "a skill's prose" true false skills/alpha/SKILL.md
expect "an agent and a record" true false agents/worker.md CHANGELOG.md
expect "a repo script" true true scripts/tdd-gate.sh
expect "a Python script" true true scripts/arch/manifest.py
expect "a skill-owned script" true true skills/alpha/scripts/check-alpha.sh
expect "a test" true true tests/scripts/tdd-gate.test.sh
expect "a hook binding" true true hooks/hooks.json
expect "a workflow" true true .github/workflows/governance.yml
expect "checkout rules" true true .gitattributes
expect "a dependency list" true true requirements-dev.txt
expect "an unknown file is not assumed to be a record" true false something-new.toml
expect "a README outside the root is not a record" true false skills/alpha/README.md
expect "one script among records" true true CHANGELOG.md scripts/gate.sh
expect "no list at all runs everything" true true ""

if [[ $FAILURES -eq 0 ]]; then echo "PASS: classify-changes"; else echo "FAIL: classify-changes: $FAILURES case(s)"; exit 1; fi
