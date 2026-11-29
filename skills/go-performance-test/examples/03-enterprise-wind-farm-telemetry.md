# Enterprise: Wind-Farm Telemetry

Self-contained. Read for the hardest case: several Go modules, dozens of benchmarks (where the multiple-comparison correction matters), allocation and memory thresholds set by requirements, tenant-shaped inputs, a deliberate slowdown the product owner accepts for one release, and a runner shared across modules. **Not run:** this product is illustrative; the scripts and file shapes are the ones proven in `01-lean-dye-lot-matcher.md`, and every number below is hypothetical.

## Input

An enterprise product: a platform that collects turbine telemetry for several wind-farm operators and forecasts output. The repository holds three Go modules: `ingest/` (decodes and validates turbine frames), `forecast/` (computes the next-hour forecast), `billing/` (monthly statements). Each operator is a tenant; how tenants are isolated is stated in the product's own `multi-tenancy-design` record, not assumed here.

Requirements:

- **NFR-PERF-11:** "Decoding one 4 KB turbine frame takes at most 20 µs and at most 3 allocations", in-process.
- **NFR-PERF-12:** "A release may not slow frame decoding or validation by more than 5%."
- **NFR-PERF-13:** "Memory per decoded frame may not grow by more than 10% in a release."
- **SLO-INGEST-LAG:** "99% of frames are queryable within 30 s of arrival", end to end: the load test's, not a benchmark's.

## What is benchmarked

- `ingest`: `DecodeFrame/size=512`, `/size=4096`, `/size=16384`; `Validate/rules=12`, `/rules=48`; `Dedup/window=1m` (from a profile): 6 benchmarks.
- `forecast`: 14 benchmarks over turbine counts and model variants, all from a profile of the hourly run.
- `billing`: 3 benchmarks, profile-found.

Tenant-shaped inputs: `Validate` runs with the largest operator's rule set (48 rules) and the smallest (12), as named cases, because the cost depends on the tenant's configuration. No benchmark measures isolation itself; that is a property of the deployed system.

## Settings for `ingest/`

```text
bench          .
packages       ./...
rounds         20
alpha          0.05
release_runner windfarm-perf-01
release_tags   v*
max_increase   sec/op     5   NFR-PERF-12
max_increase   B/op       10  NFR-PERF-13
max_increase   allocs/op  0   default-unverified
limit          DecodeFrame/size=4096  sec/op     0.00002  NFR-PERF-11
limit          DecodeFrame/size=4096  allocs/op  3        NFR-PERF-11
```

20 rounds, decided once in the test strategy because the forecast benchmarks vary more. With 6 benchmarks x 3 metrics = 18 comparisons, each is tested at 0.05 / 18 ≈ 0.0028; in `forecast/`, 14 x 2 = 28 comparisons at ≈ 0.0018. Without the correction about one unchanged forecast benchmark in twenty would be flagged by chance in every run.

## Several modules, one runner

The release job runs `make perf-release` once per module on the same dedicated runner, one after the other (a matrix over `[ingest, forecast, billing]` with `max-parallel: 1`, all on `[self-hosted, windfarm-perf-01]`). Each module writes its own `perf-out/` and its own report section; any FAIL or INVALID stops the release. The runner is a reserved bare-metal machine in the company's own data centre, CPU frequency pinned, no other jobs routed to it; the repository is internal, and the product owner recorded that only release-tag workflows may reach the runner.

## A deliberate slowdown

Release `v4.2.0` adds a checksum to every frame (a security requirement). The release run reports:

```text
| DecodeFrame/size=4096 | sec/op | 8.1 µs | 8.9 µs | +9.88% | p=0.000 n=20 | 5% (NFR-PERF-12) | REGRESSION |
Verdict: FAIL (the release is blocked until the slowdown is fixed or the product owner accepts it)
```

The limit (20 µs) is still met; the 5% rule is not. The test-strategist puts the trade-off to the product owner with the numbers. The product owner accepts it for this release, and the settings gain:

```text
accept DecodeFrame/size=4096 sec/op 12 3f9c2e1 2026-11-29 | frame checksum required by SEC-07; accepted for v4.2.0 only
```

`3f9c2e1` is `v4.1.3`'s commit. The rerun passes with the row marked ACCEPTED and listed in the report; `v4.3.0` will compare against `v4.2.0` as usual, with the checksum in both.

## What this example shows

- The percentage and the memory threshold come from requirement ids; only allocations still use a default, and say so.
- The correction grows with the number of comparisons, so a large suite does not fail at random.
- Several modules share one dedicated runner, run one after the other.
- A deliberate slowdown needs the product owner's recorded acceptance, bound to one old release.
