"""CI checks of a pull request: wait for them and refuse to merge unless green.

"No checks" is never read as green. Right after a push GitHub has not
registered them yet, and may still describe the previous commit; and a job that
`needs:` another appears only after that one finishes. So a result counts only
when it is for the commit just pushed, every check and every workflow run of
that commit has finished successfully, and the same list is seen twice.
"""

import json
import subprocess
import time

from . import gh, state

OK_CONCLUSIONS = {"SUCCESS", "NEUTRAL", "SKIPPED"}
TIMEOUT_SECONDS = 45 * 60   # the macOS job alone has taken about 15 minutes
GRACE_SECONDS = 180         # how long checks may take to appear at all
INTERVAL_SECONDS = 20
MAX_QUERY_FAILURES = 3


def evaluate(rollup, runs):
    """(verdict, detail) for one commit: 'pass', 'fail', 'wait' or 'none'.

    rollup: `gh pr view --json statusCheckRollup`; runs: `gh run list --commit
    <sha> --json name,status,conclusion`."""
    failed, pending, succeeded, names = [], [], 0, []
    for item in rollup:
        if item.get("__typename") == "StatusContext":
            name, state_ = item.get("context", "?"), (item.get("state") or "").upper()
            done, conclusion = state_ not in ("PENDING", "EXPECTED"), state_
        else:
            name = item.get("name", "?")
            done = (item.get("status") or "").upper() == "COMPLETED"
            conclusion = (item.get("conclusion") or "").upper()
        names.append(name)
        if not done:
            pending.append(name)
        elif conclusion not in OK_CONCLUSIONS:
            failed.append(f"{name} ({conclusion.lower()})")
        elif conclusion == "SUCCESS":
            succeeded += 1
    for item in runs:
        name = item.get("name", "?")
        if (item.get("status") or "").lower() != "completed":
            pending.append(f"workflow {name}")
        elif (item.get("conclusion") or "").upper() not in OK_CONCLUSIONS:
            failed.append(f"workflow {name} ({item.get('conclusion')})")
    if failed:
        return "fail", ", ".join(failed)
    if pending:
        return "wait", ", ".join(pending)
    if not rollup:
        return "none", ""
    if not succeeded:
        return "fail", "every check was skipped or neutral, so nothing was tested"
    return "pass", ", ".join(sorted(names))


def wait_for_checks(fetch, sha, *, timeout=TIMEOUT_SECONDS, grace=GRACE_SECONDS,
                    interval=INTERVAL_SECONDS, sleep=time.sleep, clock=time.monotonic, log=print):
    """Return when the checks for commit `sha` are green; raise GhError otherwise.

    fetch() returns (pull request head sha, rollup, workflow runs of `sha`)."""
    start = clock()
    seen_green = None
    query_failures = 0
    while True:
        try:
            head, rollup, runs = fetch()
            query_failures = 0
        except gh.GhError as exc:
            query_failures += 1
            if query_failures >= MAX_QUERY_FAILURES:
                raise gh.GhError(f"Could not read the CI checks, so nothing was merged: {exc}")
            head, rollup, runs = None, [], []
        if head == sha:
            verdict, detail = evaluate(rollup, runs)
        else:
            verdict, detail = "wait", "the pull request to show the pushed commit"
        elapsed = clock() - start
        if verdict == "fail":
            raise gh.GhError(f"CI failed, so nothing was merged: {detail}")
        if verdict == "pass":
            if detail == seen_green:
                log(f"CI is green: {detail}")
                return
            seen_green = detail
        else:
            seen_green = None
        if verdict == "none" and elapsed >= grace:
            raise gh.GhError(
                f"CI registered no checks within {int(grace)} s (a merge conflict stops them from "
                "starting), so nothing was merged."
            )
        if elapsed >= timeout:
            raise gh.GhError(
                f"CI was still not finished after {int(timeout // 60)} minutes, so nothing was merged."
            )
        log(f"waiting for CI ({int(elapsed)} s): {detail or 'checks to appear'}")
        sleep(interval)


def _gh_json(args):
    result = subprocess.run(["gh"] + args, cwd=state._REPO_ROOT, capture_output=True, text=True)
    if result.returncode != 0:
        raise gh.GhError(f"gh {' '.join(args)} failed:\n{result.stderr.strip()}")
    return json.loads(result.stdout)


def wait_for_pr(pr_number, sha, **options):
    """wait_for_checks() for a real pull request."""
    def fetch():
        pr = _gh_json(["pr", "view", str(pr_number), "--json", "headRefOid,statusCheckRollup"])
        runs = _gh_json(["run", "list", "--commit", sha, "--limit", "50", "--json", "name,status,conclusion"])
        return pr.get("headRefOid"), pr.get("statusCheckRollup") or [], runs

    options.setdefault("log", lambda message: print(message, flush=True))
    wait_for_checks(fetch, sha, **options)
