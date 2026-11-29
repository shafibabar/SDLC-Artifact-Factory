# Standard: Veg-Box Delivery Routing

Self-contained. Read for a typical product: a requirement that states an in-process number, an end-to-end target that must not be split, a profile-found hot path, a pull-request report that flags a slowdown, and the release gate on the product's own runner. **Not run:** this product is illustrative; the commands and file shapes are the ones proven in `01-lean-dye-lot-matcher.md`, and every number below is hypothetical.

## Input

A standard product: a Go service that plans the next morning's delivery rounds for an organic veg-box scheme (two vans, about 400 boxes a day). Requirements:

- **NFR-PERF-02:** "Planning the round for one van (up to 150 stops) takes at most 200 ms on the planning server", an in-process number for one operation.
- **SLO-PLAN-LAT:** "95% of `POST /rounds` requests answer within 2 s", end to end.
- A CPU profile taken on 2026-11-20 while planning a full day showed `postcode.Normalise` at 31% of the time.

## What is benchmarked, and why

| Benchmark | Ties to | Judged by |
|---|---|---|
| `PlanRound/stops=40`, `PlanRound/stops=150` | NFR-PERF-02 | Delta, and `limit PlanRound/stops=150 sec/op 0.2 NFR-PERF-02` |
| `Normalise` | The 2026-11-20 profile | Delta only |
| `ParseOrderCSV` | On the path of SLO-PLAN-LAT | Delta only |

Not done: "SLO-PLAN-LAT is 2 s, so give `PlanRound` 1 s and parsing 100 ms". That split is invented; the 2 s is the load test's to verify (`go-load-test`). Not done either: benchmarks for the admin pages, which no requirement or profile names.

## Settings

```text
bench          .
packages       ./...
rounds         10
alpha          0.05
release_runner vegbox-perf-01
release_tags   v*
max_increase   sec/op     10  default-unverified
max_increase   allocs/op  0   default-unverified
limit          PlanRound/stops=150  sec/op  0.2  NFR-PERF-02
```

The product owner was asked whether any requirement says how much slowdown is acceptable; none does yet, so the default 10% stays and every report says it is unverified. Comparisons: 4 benchmarks x 2 metrics = 8, so each is tested at 0.05 / 8 = 0.00625.

## A pull request that slows normalisation

The pull request adds Welsh postcode handling. `make perf-pr` runs on a GitHub-hosted runner: the merge base against the pull request, 10 alternating rounds. The job summary shows:

```text
| Normalise | sec/op | 412 ns | 538 ns | +30.58% | p=0.000 n=10 | 10% (default-unverified) | REGRESSION |
Verdict: FAIL (report only: a pull request is not blocked; the release run will block if this stays)
```

The job is green, because pull requests are report only; the reviewer sees the line. The author profiles (`go-performance-optimization`), finds a regular expression compiled on every call, moves it to a package variable, and the next push reports `Normalise ~ (p=0.247 n=10)`: PASS.

## The release

Tag `v1.6.0` starts `release.yml`. Its `performance` job calls `performance.yml`; `release-verdict` runs on `[self-hosted, vegbox-perf-01]`, a small desktop machine in the office cupboard used for nothing else, power profile fixed to performance, automatic updates scheduled for weekends only; the repository is private, and the runner is registered to it alone. The old code is `v1.5.2`. Result: PASS, `PlanRound/stops=150` median 61 ms against its 200 ms limit. `publish` ran only after that, because it `needs: [performance]`.

The test-strategist fills `go-performance-report.md`, appends the eight trend lines to `perf/trend.csv`, and puts the report to the product owner.

## What this example shows

- A requirement-stated in-process number becomes a `limit` with its id; an end-to-end target does not.
- A profile can add a benchmark without a requirement.
- The pull-request run informs; only the release run blocks.
- The release runner is the team's own, dedicated machine, and its name is in the settings.
