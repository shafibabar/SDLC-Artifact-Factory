# Python Performance Testing Checklist

Copy into the working notes and tick each line before answering or handing off. A line that cannot be ticked is either fixed or named in the answer as open.

## What is benchmarked

- [ ] Every speed- or memory-related NFR and SLO row read; the in-process functions on each path listed by id
- [ ] Functions a profile showed hot added, with the profile's date
- [ ] Nothing else benchmarked without a reason; no database, broker, network or HTTP call inside a timed call
- [ ] Each benchmark is delta only, or has a `limit` line citing the NFR or SLO id that states that number for that operation
- [ ] Peak memory measured and given a `memory_limit` only where a requirement states one; elsewhere "memory is not gated" said
- [ ] No number taken from an end-to-end latency and split into an in-process budget; no invented budget; no p99 claimed from a benchmark

## Benchmark files

- [ ] Every benchmark in `tests/performance/`, in a file with `pytestmark = pytest.mark.performance`; no `tests/benchmarks/`
- [ ] `benchmark.pedantic(..., rounds=, iterations=, warmup_rounds=)`; no plain `benchmark(...)`
- [ ] Setup before the call, the result asserted after it
- [ ] Coroutines through one `asyncio.Runner` in a plain test; no `async def` test with the fixture
- [ ] Named (parametrized) cases where input size or shape changes the cost
- [ ] Fixed inputs: no random seed, clock, network, database or file outside the repository

## Setup

- [ ] `pytest`, `pytest-benchmark` and `scipy` pinned with `==` in the dev group, and `uv.lock` updated
- [ ] The `performance` marker registered; strict markers on
- [ ] `perf/settings.conf` from `../templates/settings.md`: rounds fixed in advance (10 or more), alpha, `max_increase` with its source, `release_runner`
- [ ] The percentage comes from a requirement id, or is marked `default-unverified` and named in every report as unverified
- [ ] `scripts/run-python-performance.sh` and `scripts/check-python-performance.sh` copied unchanged
- [ ] Make targets `perf-pr` and `perf-release`; neither in `make ci` or `make test`
- [ ] `perf-out/` and `.venv/` in `.gitignore`
- [ ] `performance.yml`: runs on every pull request (no `paths:`), `workflow_call` for releases, no `release:` trigger, no compare-only schedule, no `continue-on-error` or `|| true`, actions pinned by full commit SHA, uv pinned
- [ ] No `--benchmark-compare-fail`, `--benchmark-compare`, `--benchmark-autosave` or `-n` on any performance command
- [ ] Pull-request job on a GitHub-hosted runner; release job on `[self-hosted, <release_runner>]`
- [ ] The publishing workflow calls it as a job and its publish job `needs` it
- [ ] The release runner is dedicated: nothing else routed to it, same machine each time, steady CPU settings where the OS allows; the public-repository risk put to the product owner where it applies

## Each run

- [ ] From a clean, committed tree; `run.txt` says `status=complete`
- [ ] The verdict from `check-python-performance.sh`, never a percentage read off one run, a laptop, a stored file or pytest-benchmark's own table
- [ ] Rounds not raised after seeing a result
- [ ] A renamed, added or removed benchmark declared with a reason, never left to make the run INVALID or dropped quietly
- [ ] A FAIL on a release: fixed, or an `accept` line only after the product owner's decision, with the reason
- [ ] INVALID treated as no result, never as a pass

## Report and answer

- [ ] Report from `../templates/performance-report.md` under `artifacts/<product>/quality/test-reports/`, frontmatter complete, for the product owner's approval
- [ ] It names the machine, the rounds, the figure per round, the test and the correction, each threshold's source, every limit's requirement, memory gated or not, anything not compared or accepted
- [ ] Trend lines appended to `perf/trend.csv` (trend only)
- [ ] `validate-python-performance-setup.sh` run until 0 FAIL; each WARN judged
- [ ] The answer says what was run and calls anything not run unverified
