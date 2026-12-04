#!/usr/bin/env python3
"""
tests/scripts/exec-complete-ci.test.py — the board script waits for CI and
checks it before it merges (#1569, P09-24): scripts/github-project/ghp/checks.py,
and that exec_complete.py calls it before `gh pr ready`/`merge`. No network:
what gh would answer is scripted, and time is faked.

Standalone:  python3 tests/scripts/exec-complete-ci.test.py
"""
import importlib.util
import sys
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[2]
TOOL_DIR = REPO_ROOT / "scripts" / "github-project"
sys.path.insert(0, str(TOOL_DIR))
from ghp import checks, gh  # noqa: E402

passed, failed = 0, []


def check(name, condition):
    global passed
    if condition:
        print(f"PASS: exec-complete-ci ({name})")
        passed += 1
    else:
        print(f"FAIL: exec-complete-ci ({name})")
        failed.append(name)


def job(name, conclusion="SUCCESS", status="COMPLETED"):
    return {"__typename": "CheckRun", "name": name, "status": status, "conclusion": conclusion}


def running(name):
    return job(name, conclusion="", status="IN_PROGRESS")


def run(status="completed", conclusion="success"):
    return {"name": "governance", "status": status, "conclusion": conclusion}


SHA = "abc123"
GREEN = (SHA, [job("linux"), job("macos", "SKIPPED")], [run()])
NOTHING = (SHA, [], [])


def wait(*answers, timeout=2700, grace=180):
    """wait_for_checks against scripted answers (the last one repeats).
    Returns (error message or None, number of polls)."""
    clock, polls = [0.0], [0]

    def fetch():
        answer = answers[min(polls[0], len(answers) - 1)]
        polls[0] += 1
        if isinstance(answer, Exception):
            raise answer
        return answer

    def sleep(seconds):
        clock[0] += seconds

    try:
        checks.wait_for_checks(fetch, SHA, timeout=timeout, grace=grace, interval=20,
                               sleep=sleep, clock=lambda: clock[0], log=lambda _m: None)
    except gh.GhError as exc:
        return str(exc), polls[0]
    return None, polls[0]


error, polls = wait(GREEN)
check("green checks pass, after being seen twice", error is None and polls == 2)

error, polls = wait((SHA, [running("linux")], [run("in_progress", "")]), GREEN)
check("running checks are waited for", error is None and polls == 3)

error, _ = wait((SHA, [job("linux"), job("macos", "FAILURE")], [run("completed", "failure")]))
check("a failed check refuses and is named", error is not None and "macos" in error)

error, polls = wait((SHA, [job("linux", "FAILURE"), running("macos")], [run("in_progress", "")]))
check("one failure refuses at once, without waiting for the rest", error is not None and polls == 1)

for conclusion in ("CANCELLED", "TIMED_OUT", "ACTION_REQUIRED", "STARTUP_FAILURE"):
    error, _ = wait((SHA, [job("linux", conclusion)], [run("completed", conclusion.lower())]))
    check(f"conclusion {conclusion} refuses", error is not None)

error, _ = wait((SHA, [{"__typename": "StatusContext", "context": "legacy", "state": "ERROR"}], []))
check("a failed commit status refuses", error is not None and "legacy" in error)

error, polls = wait(NOTHING, NOTHING, GREEN)
check("no checks registered yet is waited out, not read as green", error is None and polls == 4)

error, polls = wait(NOTHING)
check("checks that never register refuse after the grace period",
      error is not None and "no checks" in error and polls == 10)

error, polls = wait(("old-sha", [job("linux")], [run()]), GREEN)
check("the green result of an earlier commit is ignored", error is None and polls == 3)

# A first job finishes before the jobs that need it exist: the workflow run is
# still going, so this must not count as green.
early = (SHA, [job("what changed")], [run("in_progress", "")])
error, polls = wait(early, early, GREEN)
check("a finished first job does not pass while its workflow still runs", error is None and polls == 4)

more = (SHA, [job("linux"), job("late")], [run()])
error, polls = wait((SHA, [job("linux")], [run()]), more)
check("a check that appears late restarts the confirmation", error is None and polls == 3)

error, _ = wait((SHA, [], [run("completed", "startup_failure")]))
check("a workflow that failed to start refuses", error is not None and "governance" in error)

error, _ = wait((SHA, [job("linux", "SKIPPED")], [run("completed", "skipped")]))
check("a run in which nothing succeeded refuses", error is not None)

error, _ = wait((SHA, [running("linux")], [run("in_progress", "")]), timeout=100)
check("checks still running at the time limit refuse", error is not None and "still" in error)

error, polls = wait(gh.GhError("502"), GREEN)
check("one failed query is retried", error is None and polls == 3)

error, polls = wait(gh.GhError("502"))
check("repeated failed queries refuse", error is not None and "502" in error and polls == 3)

# exec_complete.py: CI first, then ready and merge.
source = (TOOL_DIR / "exec_complete.py").read_text(encoding="utf-8")
waits = source.find("checks.wait_for_pr(")
check("exec_complete waits before marking ready", 0 < waits < source.find('"ready"'))
check("exec_complete waits before merging", 0 < waits < source.find('"merge"'))

spec = importlib.util.spec_from_file_location("_exec_complete_under_test", TOOL_DIR / "exec_complete.py")
E = importlib.util.module_from_spec(spec)
spec.loader.exec_module(E)
check("a refused merge can be retried with nothing staged",
      E.is_merge_retry("", {"status": "in_review", "base": "wave"}) is True)
check("nothing staged is otherwise still an error",
      E.is_merge_retry("", {"status": "in_progress", "base": "wave"}) is False
      and E.is_merge_retry("", {"status": "in_review", "base": None}) is False
      and E.is_merge_retry("", None) is False)
check("staged changes are committed, not treated as a retry",
      E.is_merge_retry(" 1 file changed", {"status": "in_review", "base": "wave"}) is False)

print(f"\n--- Summary: {passed} passed, {len(failed)} failed ---")
if failed:
    sys.exit(1)
