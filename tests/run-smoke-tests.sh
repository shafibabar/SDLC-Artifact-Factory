#!/bin/bash
# run-smoke-tests.sh — single entry point for the SDLC Artifact Factory
# test suite. Runs every category, prints one PASS/FAIL line per test
# case (each category script already does this), then an overall summary.
# Exits 0 iff every case across every category passed.
#
# COST: with no arguments this is the FULL suite, and the full suite makes PAID
# MODEL CALLS (every test under tests/skills, agents, commands and hooks starts
# `claude`). The free tests are:  tests/run-smoke-tests.sh scripts schemas arch
#
# Usage:
#   tests/run-smoke-tests.sh                     # everything (paid)
#   tests/run-smoke-tests.sh scripts              # one category only
#   tests/run-smoke-tests.sh scripts schemas      # several categories
#   tests/run-smoke-tests.sh --skill vision-statement
#   tests/run-smoke-tests.sh --agent backend-engineer
#   tests/run-smoke-tests.sh --changed [ref]      # default ref: HEAD
#   add --list to any of these to see what would run, and run nothing
#
# Categories: skills agents commands hooks scripts schemas arch
#
# The 'arch' category is the governance-gate test view — the same schema +
# arch tests scripts/lint-all.sh runs as BLOCKING (tests/arch/*.test.py plus
# tests/schemas/*.schema.test.py).
#
# --skill/--agent/--changed resolve to a specific set of test files instead
# of a whole category. All three can combine; the union runs once, deduped.
#   a skill   its contract/acceptance test, every owning agent's acceptance
#             test (the agent's frontmatter `skills:` list is the ownership
#             graph), its scripts' tests, and every free test that names it
#   --changed every file that differs from <ref>, untracked files included:
#             any file of a skill or its evals, agents, commands, hooks, repo
#             scripts (and the scripts that use them), schemas and test files.
#             Commit first? Then pass the branch you started from as <ref>.
# A selection that finds no test FAILS (exit 1), and changed files that no
# test covers are listed. Evals are never run here: they are paid, and the
# command to run is printed.
set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$REPO_ROOT"

ALL_CATEGORIES=(skills agents commands hooks scripts schemas arch)

TOTAL_PASS=0
TOTAL_FAIL=0
FAILED_FILES=()

run_file() {
  local file="$1"
  local out rc
  if [[ "$file" == *.py ]]; then
    out="$(python3 "$file" 2>&1)"
  else
    out="$(bash "$file" 2>&1)"
  fi
  rc=$?
  echo "$out"
  local file_pass file_fail
  file_pass="$(grep -c '^PASS:' <<<"$out" || true)"
  file_fail="$(grep -c '^FAIL:' <<<"$out" || true)"
  TOTAL_PASS=$((TOTAL_PASS + file_pass))
  TOTAL_FAIL=$((TOTAL_FAIL + file_fail))
  if [[ $rc -ne 0 || $file_fail -gt 0 ]]; then
    FAILED_FILES+=("$file")
  fi
}

# skill_owners <skill-name> — prints, one per line, the basename (no .md) of
# every agents/*.md whose frontmatter `skills:` list contains this skill.
skill_owners() {
  local skill="$1" agent_file
  for agent_file in "$REPO_ROOT"/agents/*.md; do
    if grep -qE "^[[:space:]]*-[[:space:]]*${skill}[[:space:]]*\$" "$agent_file"; then
      basename "$agent_file" .md
    fi
  done
}

declare -a RESOLVED=()
declare -a UNCOVERED=()
declare -a EVAL_SKILLS=()

add_file() {
  [[ -f "$1" ]] && RESOLVED+=("$1")
  return 0
}

# add_mentioning <extended regex> — every free test that names it.
add_mentioning() {
  local file
  while IFS= read -r file; do
    add_file "$file"
  done < <(grep -lE -- "$1" "$REPO_ROOT"/tests/scripts/*.test.* "$REPO_ROOT"/tests/arch/*.test.* \
             "$REPO_ROOT"/tests/schemas/*.test.* 2>/dev/null)
}

note_evals() {
  [[ -d "$REPO_ROOT/evals/$1" ]] && EVAL_SKILLS+=("$1")
  return 0
}

resolve_skill_files() {
  local skill="$1" owner script
  # The skill's own scripts: a test may build the skill's path from a variable.
  for script in "$REPO_ROOT"/skills/"$skill"/scripts/*; do
    [[ -f "$script" ]] && add_script_tests "skills/$skill/scripts/${script##*/}"
  done
  add_file "$REPO_ROOT/tests/skills/${skill}.contract.sh"
  add_file "$REPO_ROOT/tests/skills/${skill}.acceptance.sh"
  while IFS= read -r owner; do
    [[ -z "$owner" ]] && continue
    add_file "$REPO_ROOT/tests/agents/${owner}.acceptance.sh"
  done < <(skill_owners "$skill")
  add_mentioning "skills/${skill}(\$|[^a-z0-9-])"
  note_evals "$skill"
}

resolve_agent_files() {
  add_file "$REPO_ROOT/tests/agents/$1.contract.sh"
  add_file "$REPO_ROOT/tests/agents/$1.acceptance.sh"
}

# add_script_tests <repo-relative script> — the tests named after it or naming it.
add_script_tests() {
  local base stem
  base="${1##*/}"
  stem="${base%.*}"
  add_file "$REPO_ROOT/tests/scripts/${stem}.test.sh"
  add_file "$REPO_ROOT/tests/scripts/${stem}.test.py"
  add_file "$REPO_ROOT/tests/arch/${stem}.test.sh"
  add_file "$REPO_ROOT/tests/arch/${stem}.test.py"
  add_mentioning "(^|[^A-Za-z0-9_-])${base//./[.]}(\$|[^A-Za-z0-9_-])"
}

# A repo script: its own tests, the tests of the scripts that use it (one level),
# and, for scripts in a subfolder, the tests that name that folder.
resolve_repo_script() {
  local path="$1" base stem user sub
  base="${path##*/}"
  stem="${base%.*}"
  add_script_tests "$path"
  while IFS= read -r user; do
    [[ "${user#$REPO_ROOT/}" == "$path" ]] && continue
    add_script_tests "${user#$REPO_ROOT/}"
  done < <(grep -rlE --exclude='*.pyc' --exclude='*.md' --exclude='*.json' -- \
             "(^|[^A-Za-z0-9_-])${base//./[.]}(\$|[^A-Za-z0-9_-])|^[[:space:]]*(from|import) ${stem}([[:space:].]|\$)" \
             "$REPO_ROOT/scripts" 2>/dev/null)
  sub="${path#scripts/}"
  if [[ "$sub" == */* ]]; then
    sub="${sub%%/*}"
    add_mentioning "scripts/${sub}/|[\"']${sub}[\"']"
  fi
}

resolve_changed_file() {
  local path="$1" name file
  case "$path" in
    skills/*/*)
      name="${path#skills/}"; name="${name%%/*}"
      resolve_skill_files "$name"
      # (a deleted or renamed script is no longer in the folder)
      case "$path" in skills/*/scripts/*) add_script_tests "$path" ;; esac
      ;;
    evals/*/*)
      name="${path#evals/}"; name="${name%%/*}"
      resolve_skill_files "$name"
      ;;
    agents/*.md)
      name="${path#agents/}"; resolve_agent_files "${name%.md}"
      ;;
    commands/*.md)
      name="${path#commands/}"; add_file "$REPO_ROOT/tests/commands/${name%.md}.test.sh"
      ;;
    hooks/*)
      for file in "$REPO_ROOT"/tests/hooks/*.test.sh; do add_file "$file"; done
      add_mentioning "hooks[.]json"
      ;;
    scripts/*)
      resolve_repo_script "$path"
      ;;
    schemas/*)
      for file in "$REPO_ROOT"/tests/schemas/*.test.*; do add_file "$file"; done
      add_mentioning "${path##*/}"
      ;;
    tests/*.test.sh|tests/*.test.py|tests/*.contract.sh|tests/*.acceptance.sh)
      add_file "$REPO_ROOT/$path"
      ;;
    tests/*)
      add_script_tests "$path"
      ;;
  esac
}

CHANGED_COUNT=-1
resolve_changed() {
  local ref="$1" line before changed
  if ! changed="$(git -C "$REPO_ROOT" -c core.quotePath=false diff --name-only --no-renames "$ref" -- 2>/dev/null)"; then
    echo "--changed: git cannot compare with '$ref'" >&2
    exit 2
  fi
  changed="$changed
$(git -C "$REPO_ROOT" -c core.quotePath=false ls-files --others --exclude-standard)"
  CHANGED_COUNT=0
  CHANGED_REF="$ref"
  while IFS= read -r line; do
    [[ -z "$line" ]] && continue
    CHANGED_COUNT=$((CHANGED_COUNT + 1))
    before=${#RESOLVED[@]}
    resolve_changed_file "$line"
    [[ ${#RESOLVED[@]} -eq $before ]] && UNCOVERED+=("$line")
  done <<<"$changed"
}

# is_paid <test file> — true when running it starts `claude`.
is_paid() {
  case "$1" in
    */tests/skills/*|*/tests/agents/*|*/tests/commands/*|*/tests/hooks/*) return 0 ;;
  esac
  return 1
}

# dedupe — stdin lines, first occurrence kept, blanks dropped.
dedupe() { awk 'NF && !seen[$0]++'; }

# announce <test file...> — what is about to run, and what it costs.
announce() {
  local file paid=0
  for file in "$@"; do
    [[ $LIST_ONLY -eq 1 ]] && echo "selected: ${file#$REPO_ROOT/}"
    is_paid "$file" && paid=$((paid + 1))
  done
  if [[ $paid -gt 0 ]]; then
    echo "NOTE: $paid of these $# test files make paid model calls (they start 'claude')."
  fi
}

SELECTOR_MODE=0
LIST_ONLY=0
CHANGED_REF=""
OTHER_SELECTOR=0
POSITIONAL=()

while [[ $# -gt 0 ]]; do
  case "$1" in
    --list)
      LIST_ONLY=1
      shift
      ;;
    --skill)
      SELECTOR_MODE=1; OTHER_SELECTOR=1
      resolve_skill_files "$2"
      shift 2
      ;;
    --agent)
      SELECTOR_MODE=1; OTHER_SELECTOR=1
      resolve_agent_files "$2"
      shift 2
      ;;
    --changed)
      SELECTOR_MODE=1
      if [[ $# -ge 2 && "$2" != --* ]]; then
        resolve_changed "$2"
        shift 2
      else
        resolve_changed "HEAD"
        shift 1
      fi
      ;;
    *)
      POSITIONAL+=("$1")
      shift
      ;;
  esac
done

if [[ $SELECTOR_MODE -eq 1 ]]; then
  # Deduplicate, keeping order. A read loop, not `mapfile` (Bash 4+; macOS
  # ships Bash 3.2, where an empty array is also "unset" under `set -u`).
  DEDUPED=()
  while IFS= read -r _line; do
    DEDUPED+=("$_line")
  done < <(printf '%s\n' ${RESOLVED[@]+"${RESOLVED[@]}"} | dedupe)
  RESOLVED=(${DEDUPED[@]+"${DEDUPED[@]}"})

  if [[ $CHANGED_COUNT -eq 0 && $OTHER_SELECTOR -eq 0 ]]; then
    echo "--changed: no files differ from $CHANGED_REF, so there is nothing to test."
    echo "Already committed? Name the branch you started from: --changed <ref>"
    exit 0
  fi

  echo "=== selected ==="
  if [[ ${#RESOLVED[@]} -gt 0 ]]; then
    announce "${RESOLVED[@]}"
  fi
  if [[ ${#UNCOVERED[@]} -gt 0 ]]; then
    echo "WARNING: no test covers these changed files:"
    printf '  %s\n' "${UNCOVERED[@]}"
    echo "The governance gate checks structure: bash scripts/lint-all.sh"
  fi
  if [[ ${#EVAL_SKILLS[@]} -gt 0 ]]; then
    echo "Skills with evals, which may now be out of date. Not run here (paid model calls):"
    printf '%s\n' "${EVAL_SKILLS[@]}" | dedupe | sed 's#^#  tests/run-skill-evals.sh #'
  fi
  if [[ ${#RESOLVED[@]} -eq 0 ]]; then
    echo "FAIL: nothing selected — no test was run."
    exit 1
  fi
  [[ $LIST_ONLY -eq 1 ]] && exit 0
  for file in "${RESOLVED[@]}"; do
    run_file "$file"
  done
  echo
else
  if [[ ${#POSITIONAL[@]} -gt 0 ]]; then
    CATEGORIES=("${POSITIONAL[@]}")
  else
    CATEGORIES=("${ALL_CATEGORIES[@]}")
  fi

  for category in "${CATEGORIES[@]}"; do
    case "$category" in
      skills|agents|commands|hooks)
        echo "NOTE: the '$category' tests make paid model calls (they start 'claude')."
        ;;
    esac
  done

  for category in "${CATEGORIES[@]}"; do
    # 'arch' is the governance-gate view: it is not a single tests/<name>
    # directory but the exact set scripts/lint-all.sh treats as BLOCKING —
    # the arch tests plus the component-schema tests. Special-cased here so a
    # full run and `run-smoke-tests.sh arch` both exercise the gate's tests.
    if [[ "$category" == "arch" ]]; then
      echo "=== arch ==="
      shopt -s nullglob
      # *.test.py + the component-schema tests are exactly what lint-all.sh runs
      # as BLOCKING. The shell arch tests (*.test.sh — e.g. lint-all.test.sh,
      # the gate's own contract test) are added HERE and deliberately NOT to the
      # gate's step 1: the gate globbing *.test.sh would make it run
      # lint-all.test.sh, which runs the gate, recursing without end. Running
      # them here is what keeps them from rotting unnoticed.
      files=("$REPO_ROOT"/tests/arch/*.test.py "$REPO_ROOT"/tests/schemas/*.schema.test.py
             "$REPO_ROOT"/tests/arch/*.test.sh)
      shopt -u nullglob
      if [[ ${#files[@]} -eq 0 ]]; then
        echo "(no tests in this category yet)"
      elif [[ $LIST_ONLY -eq 1 ]]; then
        announce "${files[@]}"
      else
        for file in "${files[@]}"; do
          run_file "$file"
        done
      fi
      echo
      continue
    fi
    dir="$REPO_ROOT/tests/$category"
    if [[ ! -d "$dir" ]]; then
      echo "Unknown category: $category (expected one of: ${ALL_CATEGORIES[*]})" >&2
      exit 1
    fi
    echo "=== $category ==="
    shopt -s nullglob
    files=("$dir"/*.test.sh "$dir"/*.contract.sh "$dir"/*.acceptance.sh "$dir"/*.test.py)
    shopt -u nullglob
    if [[ ${#files[@]} -eq 0 ]]; then
      echo "(no tests in this category yet)"
      continue
    fi
    if [[ $LIST_ONLY -eq 1 ]]; then
      announce "${files[@]}"
    else
      for file in "${files[@]}"; do
        run_file "$file"
      done
    fi
    echo
  done
fi

[[ $LIST_ONLY -eq 1 ]] && exit 0

echo "=========================================="
echo "TOTAL: $TOTAL_PASS passed, $TOTAL_FAIL failed"
if [[ ${#FAILED_FILES[@]} -gt 0 ]]; then
  echo "Files with failures:"
  for f in "${FAILED_FILES[@]}"; do
    echo "  - ${f#$REPO_ROOT/}"
  done
  exit 1
fi
exit 0
