# When It Runs, and on Which Machine

Self-contained. Read when wiring the performance comparison into a product's pipelines, when choosing or preparing the release runner, or when someone asks for the gate on every pull request, on a release event, with a path filter, or against a stored baseline.

## Two runs, one method

Both runs use the same method: the old and the new code are benchmarked side by side in the same job, on the same machine, alternating round by round, each in its own environment built from its own `uv.lock`. That comparison alone decides (D048, 2026-11-29; W3-D21). A stored file of earlier results is kept only as a trend across releases and never decides.

| Run | Old code | Runner | Effect |
|---|---|---|---|
| Pull request (`make perf-pr`) | The merge base of the pull request and its target branch | GitHub-hosted | **Report only.** The verdict is written to the job summary and the uploaded `perf-out/`; the pull request is not blocked. INVALID still fails the job, because a report that measured nothing must not look green |
| Release (`make perf-release`) | The last release tag before this one | The product team's **dedicated self-hosted runner** | **Blocks.** The publishing job `needs` it: a FAIL, INVALID or cancelled run means no release |

Every product size runs both, lean included (D048.2). Size changes how many benchmarks there are, never the gate.

## Why not other triggers

- **Not `release: published`.** That event fires after the release is public, so it cannot stop it. The release workflow calls the performance workflow as a job (`workflow_call`) and its publishing job lists that job in `needs:`, so the comparison finishes first.
- **No `paths:` filter.** When a path filter skips a workflow, a required check from it stays Pending and blocks the merge (GitHub's documentation), and a filter such as `src/**` misses `uv.lock`, where a dependency change can slow everything. The pull-request job always runs.
- **Not inside `make ci` or `make test`.** Ten or more rounds on two environments take minutes; the comparison is its own job.
- **No compare-only schedule.** A nightly job comparing against a stored baseline is the method D048 replaced.

## The first release

With no earlier release tag there is nothing to compare. The runner measures the new code alone (`old_commit=none`), and the verdict judges only the absolute limits that cite a requirement, then reports "first release". Later releases compare against the tag before them.

## A deliberate slowdown

When a change is meant to cost time (a new validation step, an audit write), the release comparison will flag it. The product owner may accept it for that one release: an `accept` line in `perf/settings.conf` naming the benchmark, the most it may grow, the old release's commit and the date, with the reason. It applies only against that old commit, so the next release is judged normally against the new, slower code. Without it, the release waits for a fix.

## The dedicated self-hosted runner

The release verdict runs on a machine the product team owns and keeps for this job (product owner, 2026-11-29). What makes it dedicated:

1. **Nothing else runs on it.** Register it for this repository only, give it a label used by no other job (for example `perf-runner-01`), and route only the release comparison to it with `runs-on: [self-hosted, perf-runner-01]`. Put that same name in `release_runner`; the verdict refuses a release run whose `RUNNER_ENVIRONMENT` is not `self-hosted` or whose `RUNNER_NAME` is not that name (GitHub sets both variables in every job). This catches mistakes, not deliberate tampering.
2. **The same machine every time.** One physical or reserved machine, not an autoscaled pool, so release after release compares like with like. The runner writes its platform to `run.txt`; record the model and CPU in each report.
3. **Steady speed.** Where the operating system allows: a fixed CPU frequency or performance power profile, turbo or boost off, no power saving, mains power, no other services or scheduled jobs (backups, updates, indexing) during the run.
4. **Pinned tools.** uv pinned in the workflow; Python from `.python-version`; pytest, pytest-benchmark and scipy pinned in the dev group and the lock file. The runner refuses two Python versions.

**Security.** GitHub's secure-use guidance says self-hosted runners "should almost never be used for public repositories", because anyone can open a pull request and compromise the environment, and that a self-hosted runner "can be persistently compromised by untrusted code in a workflow". Therefore: pull-request reports never run on it; only the release workflow, triggered by a pushed release tag, reaches it; and in a public repository the product owner decides whether to keep the runner at all.

**Not proven here.** This skill's lab ran on one Apple-silicon Mac, not on GitHub Actions, not on a self-hosted runner and not on Linux. Registering the runner, the label routing, the two variables' values on a real runner and the runner's noise are unverified until the product's first release run.

## Run time

Each round starts pytest once per side; a benchmark's `rounds` and `iterations` fix how long it takes. Ten rounds of five benchmarks (about 0.1 s each per side) took 16 seconds on the lab Mac, including both `uv sync --frozen` steps against a warm cache. Fix the round count in advance (at least 10, more if the release runner is noisy); never raise it after seeing a result.
