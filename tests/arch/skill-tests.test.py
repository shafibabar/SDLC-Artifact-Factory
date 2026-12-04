#!/usr/bin/env python3
"""
tests/arch/skill-tests.test.py — every skill has something that tests its
behaviour: a contract or acceptance test under tests/skills/, or an eval suite
under evals/ (#1569, P00-2). This only checks that the files exist; running them
makes paid model calls, and nothing here runs them.

Runs in the governance gate (tests/arch/*.test.py), so it is BLOCKING.
Standalone:  python3 tests/arch/skill-tests.test.py
"""
import sys
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[2]
# Skills known to have no test yet. Writing one needs a model run to prove it.
# Remove a name once its test exists; never add one for a new skill.
UNTESTED = {"memory-recall"}


def is_tested(name: str) -> bool:
    return ((REPO_ROOT / "tests" / "skills" / f"{name}.contract.sh").is_file()
            or (REPO_ROOT / "tests" / "skills" / f"{name}.acceptance.sh").is_file()
            or any((REPO_ROOT / "evals" / name).glob("*/prompt.md")))


names = sorted(p.parent.name for p in (REPO_ROOT / "skills").glob("*/SKILL.md"))
missing = [n for n in names if not is_tested(n) and n not in UNTESTED]
stale = sorted(n for n in UNTESTED if n not in names or is_tested(n))

failures = 0
for label, bad in ((f"every skill has a test or an eval suite ({len(names)} skills)", missing),
                   ("the untested list holds only skills that are still untested", stale)):
    if bad:
        print(f"FAIL: skill-tests ({label}): {', '.join(bad)}")
        failures += 1
    else:
        print(f"PASS: skill-tests ({label})")
sys.exit(1 if failures else 0)
