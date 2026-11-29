# Standard: Marina Mooring Allocation

Self-contained. Read for a typical product: a requirement that states an in-process number, an end-to-end target that must not be split, a profile-found hot path, a coroutine handler benchmarked with an in-memory double, a pull-request report that flags a slowdown, and the release gate on the product's own runner. **Not run:** this product is illustrative; the commands and file shapes are the ones proven in `01-lean-tea-blend-counter.md`, and every number below is hypothetical.

## Input

A standard product: a FastAPI service that allocates visitor berths in a marina (about 300 berths, 40 arrivals a day in season). Requirements:

- **NFR-PERF-04:** "Allocating a berth for one arrival against the full berth plan takes at most 20 ms on the harbour office server", an in-process number for one operation.
- **SLO-BOOK-LAT:** "95% of `POST /arrivals` requests answer within 1.5 s", end to end.
- A py-spy profile taken on 2026-11-18 during the morning arrivals showed `tide.window_for` at 27% of the time.

## What is benchmarked, and why

| Benchmark | Ties to | Judged by |
|---|---|---|
| `test_allocate_berth[berths=80]`, `test_allocate_berth[berths=300]` | NFR-PERF-04 | Delta, and `limit test_allocate_berth[berths=300] 0.02 NFR-PERF-04` |
| `test_tide_window` | The 2026-11-18 profile | Delta only |
| `test_register_arrival_handler` | On the path of SLO-BOOK-LAT | Delta only; the handler's coroutine runs through one `asyncio.Runner` against an in-memory double of its repository port, so no database is timed |

Not done: "SLO-BOOK-LAT is 1.5 s, so give allocation 1 s and the handler 100 ms". That split is invented; the 1.5 s is the load test's to verify (`python-load-test`). Not done either: benchmarks for the harbour-master reports, which no requirement or profile names. No requirement states a memory figure, so memory is not gated and every report says so.

## Settings

```text
rounds         10
alpha          0.05
release_runner marina-perf-01
release_tags   v*
max_increase   10  default-unverified
limit          test_allocate_berth[berths=300]  0.02  NFR-PERF-04
```

The product owner was asked whether any requirement says how much slowdown is acceptable; none does yet, so the default 10% stays and every report says it is unverified. Benchmarks: 4, so each is tested at 0.05 / 4 = 0.0125.

## A pull request that slows the tide lookup

The pull request adds spring-tide corrections. `make perf-pr` runs on a GitHub-hosted runner: the merge base against the pull request, 10 alternating rounds, each side in its own `.venv` from its own `uv.lock`. The job summary shows:

```text
| test_tide_window | 41.2 µs | 63.8 µs | +54.85% | p=1.08e-05 n=10+10 | 10% (default-unverified) | REGRESSION |
Verdict: FAIL (report only: a pull request is not blocked; the release run will block if this stays)
```

The job is green, because pull requests are report only; the reviewer sees the line. The author profiles (`python-performance-optimization`), finds the tide table rebuilt on every call, caches it at import, and the next push reports `test_tide_window ~ (+0.40%) p=0.684`: PASS.

## The release

Tag `v2.3.0` starts `release.yml`. Its `performance` job calls `performance.yml`; `release-verdict` runs on `[self-hosted, marina-perf-01]`, a small machine in the harbour office used for nothing else, power profile fixed to performance, updates scheduled for Sunday nights; the repository is private, and the runner is registered to it alone. The old code is `v2.2.1`. Result: PASS, `test_allocate_berth[berths=300]` median 6.1 ms against its 20 ms limit. `publish` ran only after that, because it `needs: [performance]`.

The test-strategist fills `python-performance-report.md`, appends the four trend lines to `perf/trend.csv`, and puts the report to the product owner.

## What this example shows

- A requirement-stated in-process number becomes a `limit` with its id; an end-to-end target does not.
- A profile can add a benchmark without a requirement.
- A coroutine handler is benchmarked through `asyncio.Runner` with its port doubled; I/O stays with the load test.
- The pull-request run informs; only the release run blocks.
