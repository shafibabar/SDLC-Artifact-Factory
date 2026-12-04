#!/bin/bash
# Tests tests/run-smoke-tests.sh itself: which test files --changed, --skill and
# --agent select, and that an empty selection fails (#1569). It runs a COPY of the
# runner inside a throwaway repository full of stub tests, so nothing here can
# reach a model or recurse into this suite.
set -uo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
TMP="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$TMP"' EXIT
FAILURES=0
R="$TMP/repo"

ok()  { echo "PASS: run-smoke-tests ($1)"; }
bad() { echo "FAIL: run-smoke-tests ($1)"; printf '%s\n' "$OUT" | sed 's/^/    | /' | head -20; FAILURES=$((FAILURES + 1)); }

put() {  # <path> <line...>
  local path="$R/$1"; shift
  mkdir -p "$(dirname "$path")"
  printf '%s\n' "$@" > "$path"
}
stub() { put "$1" "#!/bin/bash" "# $2" "echo \"stub ran\""; }

mkdir -p "$R/tests"
cp "$REPO_ROOT/tests/run-smoke-tests.sh" "$R/tests/run-smoke-tests.sh"

put skills/alpha/SKILL.md "alpha"
put skills/alpha/references/guide.md "guide"
put skills/alpha/scripts/check-alpha.sh "echo"
put skills/alpha-two/SKILL.md "alpha two"
put skills/beta/SKILL.md "beta"
put skills/gamma/SKILL.md "gamma"
put evals/gamma/case/prompt.md "p"
put agents/worker.md "---" "skills:" "  - alpha" "---"
put agents/loner.md "---" "skills:" "  - beta" "---"
put commands/sdlc-go.md "go"
put hooks/hooks.json "{}"
put skills/delta/scripts/run-delta.sh "echo"
stub tests/scripts/run-delta.test.sh 'S="$REPO_ROOT/skills/${WHICH:-delta}/scripts/run-delta.sh"'
put skills/delta/SKILL.md "delta"
put scripts/gate.sh "from_lib"
put scripts/shared_lib.py "x = 1"
put scripts/uses-lib.sh "from shared_lib import x"
put scripts/orphan.sh "echo"
put schemas/thing.schema.json "{}"
put README.md "read me"

stub tests/skills/alpha.contract.sh "stub"
stub tests/skills/alpha-two.contract.sh "stub"
stub tests/agents/worker.acceptance.sh "stub"
stub tests/commands/sdlc-go.test.sh "stub"
stub tests/hooks/hooks-wiring.test.sh "stub"
stub tests/scripts/check-alpha.test.sh 'S="$REPO_ROOT/skills/alpha/scripts/check-alpha.sh"'
stub tests/scripts/alpha-two.test.sh 'S="$REPO_ROOT/skills/alpha-two/SKILL.md"'
stub tests/scripts/alpha-copies.test.sh 'compares check-alpha.sh with its copy'
stub tests/scripts/gate.test.sh 'S="$REPO_ROOT/scripts/gate.sh"'
stub tests/scripts/uses-lib.test.sh 'S="$REPO_ROOT/scripts/uses-lib.sh"'
stub tests/schemas/thing.schema.test.sh "stub"
put tests/schemas/thing.schema.test.py "print('stub ran')"

(
  cd "$R" && git init -q && git config user.email t@example.invalid && git config user.name t \
    && git add -A && git commit -qm base
) || { echo "FAIL: run-smoke-tests (fixture repository)"; exit 1; }

runner() { OUT="$(cd "$R" && /bin/bash tests/run-smoke-tests.sh "$@" 2>&1)"; RC=$?; }
reset() { (cd "$R" && git checkout -q -- . && git clean -qfd); }
change() { printf 'changed\n' >> "$R/$1"; }
selected() { grep -x "selected: $1" >/dev/null <<<"$OUT"; }
says() { grep -F -- "$1" >/dev/null <<<"$OUT"; }

# has <case> <test file...>; hasnt <case> <test file...>
has()   { local n="$1" f; shift; for f in "$@"; do if selected "$f"; then ok "$n selects $f"; else bad "$n selects $f"; fi; done; }
hasnt() { local n="$1" f; shift; for f in "$@"; do if selected "$f"; then bad "$n leaves out $f"; else ok "$n leaves out $f"; fi; done; }
exits() { if [[ $RC -eq $2 ]]; then ok "$1 exits $2"; else bad "$1 exits $2 (got $RC)"; fi; }

# a file of a skill other than SKILL.md
change skills/alpha/references/guide.md; runner --changed --list
has "a skill reference change" tests/skills/alpha.contract.sh tests/scripts/check-alpha.test.sh tests/agents/worker.acceptance.sh
hasnt "a skill reference change" tests/skills/alpha-two.contract.sh tests/scripts/alpha-two.test.sh tests/scripts/gate.test.sh
exits "a skill reference change" 0
reset

change skills/alpha/scripts/check-alpha.sh; runner --changed --list
has "a skill script change" tests/scripts/check-alpha.test.sh tests/scripts/alpha-copies.test.sh
if says "paid model calls"; then ok "a selection with model tests says they are paid"; else bad "a selection with model tests says they are paid"; fi
reset

put skills/alpha/templates/new.md "untracked"; runner --changed --list
has "a new, untracked skill file" tests/skills/alpha.contract.sh
reset

change scripts/gate.sh; runner --changed --list
has "a repo script change" tests/scripts/gate.test.sh
hasnt "a repo script change" tests/scripts/check-alpha.test.sh tests/skills/alpha.contract.sh
reset

change scripts/shared_lib.py; runner --changed --list
has "a shared module change reaches its users' tests" tests/scripts/uses-lib.test.sh
reset

change hooks/hooks.json; runner --changed --list
has "a hooks change" tests/hooks/hooks-wiring.test.sh
reset

change commands/sdlc-go.md; runner --changed --list
has "a command change" tests/commands/sdlc-go.test.sh
reset

change schemas/thing.schema.json; runner --changed --list
has "a schema change" tests/schemas/thing.schema.test.py
reset

change tests/scripts/gate.test.sh; runner --changed --list
has "a changed test file" tests/scripts/gate.test.sh
reset

change skills/gamma/SKILL.md; runner --changed --list
if says "tests/run-skill-evals.sh gamma"; then ok "a skill with evals names the eval command"; else bad "a skill with evals names the eval command"; fi
exits "a changed skill whose only check is a paid eval" 1
reset

change scripts/orphan.sh; runner --changed
exits "a changed script that no test covers" 1
if says "scripts/orphan.sh"; then ok "the uncovered file is named"; else bad "the uncovered file is named"; fi
reset

change README.md; change scripts/gate.sh; runner --changed
exits "a covered and an uncovered file together" 0
if says "no test covers" && says "README.md"; then ok "the uncovered file is reported beside a passing run"; else bad "the uncovered file is reported beside a passing run"; fi
if says "stub ran"; then ok "the selected stub test ran"; else bad "the selected stub test ran"; fi
reset

runner --changed
exits "no changed files at all" 0
if says "no files differ from HEAD"; then ok "nothing changed is said plainly"; else bad "nothing changed is said plainly"; fi

change scripts/gate.sh; (cd "$R" && git commit -qam second); runner --changed HEAD~1 --list
has "an explicit base ref" tests/scripts/gate.test.sh
runner --changed no-such-ref
exits "an unknown base ref" 2

change skills/delta/SKILL.md; runner --changed --list
has "a skill whose script test builds the path from a variable" tests/scripts/run-delta.test.sh
reset

runner --skill alpha --list
has "--skill" tests/skills/alpha.contract.sh tests/scripts/check-alpha.test.sh tests/agents/worker.acceptance.sh
runner --skill no-such-skill
exits "--skill that selects nothing" 1
runner --agent loner
exits "--agent that has no test" 1

runner skills --list
if says "paid model calls"; then ok "a model category says it is paid"; else bad "a model category says it is paid"; fi
runner scripts --list
if says "paid model calls"; then bad "a free category does not claim to be paid"; else ok "a free category does not claim to be paid"; fi

if [[ $FAILURES -eq 0 ]]; then echo "PASS: run-smoke-tests"; else echo "FAIL: run-smoke-tests: $FAILURES case(s)"; exit 1; fi
