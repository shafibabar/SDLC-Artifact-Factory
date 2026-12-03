#!/bin/bash
# Test for react-e2e-testing's copy of the end-to-end environment script. The
# program (from `set -uo pipefail` down) must be the one go-e2e-test owns; its
# behaviour is tested in run-e2e-environment.test.sh. Needs nothing installed.
set -uo pipefail
unset RUNNER_ENVIRONMENT RUNNER_NAME
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../lib/harness.sh"
COPY="$REPO_ROOT/skills/react-e2e-testing/scripts/run-e2e-environment.sh"
OWNER="$REPO_ROOT/skills/go-e2e-test/scripts/run-e2e-environment.sh"
FAILURES=0

if python3 -I - "$COPY" "$OWNER" <<'PY'
import sys
def program(path):
    text = open(path, encoding="utf-8").read()
    return text[text.index("\nset -uo pipefail\n"):]
sys.exit(0 if program(sys.argv[1]) == program(sys.argv[2]) else 1)
PY
then echo "PASS: the program is identical to go-e2e-test's copy"; else echo "FAIL: run-e2e-environment.sh differs from go-e2e-test's copy; change both together"; FAILURES=$((FAILURES + 1)); fi

if grep -F "react-e2e-testing's copy of the script go-e2e-test owns" "$COPY" > /dev/null; then echo "PASS: the copy says whose script it is"; else echo "FAIL: the copy's header does not name its owner"; FAILURES=$((FAILURES + 1)); fi

if [ -x "$COPY" ]; then echo "PASS: the copy is executable"; else echo "FAIL: the copy is not executable"; FAILURES=$((FAILURES + 1)); fi

out="$(bash "$COPY" --nonsense 2>&1)"; rc=$?
if [ "$rc" -eq 2 ] && grep -F "usage" > /dev/null <<< "$out"; then echo "PASS: usage"; else echo "FAIL: usage: exit $rc"; FAILURES=$((FAILURES + 1)); fi

if [ "$FAILURES" -eq 0 ]; then echo "PASS: react-e2e-testing run-e2e-environment.sh (all cases)"; exit 0; fi
echo "FAIL: react-e2e-testing run-e2e-environment.sh ($FAILURES cases)"; exit 1
