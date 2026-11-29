# Enterprise: Rail Freight Wagon Planning

Self-contained. Read for the hardest case: several Python packages, many benchmarks (where the Bonferroni correction matters), a memory requirement, tenant-shaped inputs, a deliberate slowdown the product owner accepts for one release, more rounds decided in advance, and a runner shared across packages. **Not run:** this product is illustrative; the scripts and file shapes are the ones proven in `01-lean-tea-blend-counter.md`, and every number below is hypothetical.

## Input

An enterprise product: a platform that plans wagon loads and train formations for several rail freight operators. The repository holds three uv projects, each with its own `pyproject.toml`, `uv.lock` and `perf/settings.conf`: `loading/` (packs consignments into wagons), `formation/` (orders wagons into a train within axle-load rules), `tariff/` (prices a consignment). Each operator is a tenant; how tenants are isolated is stated in the product's own `multi-tenancy-design` record, not assumed here.

Requirements:

- **NFR-PERF-21:** "Packing a 60-wagon train's consignments takes at most 250 ms", in-process.
- **NFR-PERF-22:** "A release may not slow loading or formation by more than 5%."
- **NFR-MEM-23:** "Packing a 60-wagon train peaks at no more than 48 MiB of Python memory."
- **SLO-PLAN-AVAIL:** "99.5% of planning requests succeed each month", end to end: the deployed system's, not a benchmark's.

## What is benchmarked

- `loading`: `test_pack[wagons=20]`, `[wagons=60]`, `[wagons=120]`; `test_axle_check[rules=small-operator]`, `[rules=large-operator]`; `test_consignment_parse` (from a profile): 6 benchmarks.
- `formation`: 14 benchmarks over train lengths and rule sets, all from a profile of the nightly planning run.
- `tariff`: 3 benchmarks, profile-found.

Tenant-shaped inputs: `test_axle_check` runs with the largest operator's rule set and the smallest, as named cases, because the cost depends on the tenant's configuration. No benchmark measures isolation itself; that is a property of the deployed system.

## Settings for `loading/`

```text
rounds         20
alpha          0.05
release_runner freight-perf-01
release_tags   v*
max_increase   5  NFR-PERF-22
limit          test_pack[wagons=60]  0.25      NFR-PERF-21
memory_limit   test_pack[wagons=60]  50331648  NFR-MEM-23
```

20 rounds, decided once in the test strategy because the formation benchmarks vary more; never raised after a result. With 6 benchmarks, each is tested at 0.05 / 6 ≈ 0.0083; in `formation/`, 14 benchmarks at ≈ 0.0036. Without the correction about one unchanged formation benchmark in twenty would look changed by chance in every run. With 20 rounds and timing figures (no ties), scipy computes the exact p, as benchstat would. Only `test_pack[wagons=60]` records `peak_bytes`, because only it has a memory requirement; every report says memory is otherwise not gated.

## The release with an accepted slowdown

Release `v5.0.0` adds a mandatory dangerous-goods segregation check to packing. The release run on `[self-hosted, freight-perf-01]`, old code `v4.9.3`, reports:

```text
| test_pack[wagons=60] | 142.0 ms | 155.3 ms | +9.37% | p=6.8e-08 n=20+20 | 5% (NFR-PERF-22) | REGRESSION |
| test_pack[wagons=60] time per call <= 250 ms | NFR-PERF-21 | median 155.3 ms | met |
| test_pack[wagons=60] peak memory <= 50331648 B | NFR-MEM-23 | largest peak 41203712 B | met |
Verdict: FAIL (the release is blocked until the slowdown is fixed or the product owner accepts it)
```

The check is required by regulation. The test-strategist puts the report to the product owner, who accepts it for this release; the line added to `loading/perf/settings.conf`:

```text
accept test_pack[wagons=60] 12 9c41e07 2026-11-29 | Dangerous-goods segregation is mandatory from v5.0.0; still within NFR-PERF-21's 250 ms
```

The verdict, run again on the same results with the accept line (no new rounds), passes with `ACCEPTED by the product owner 2026-11-29 (up to 12%)`, and the report lists the accepted slowdown. At `v5.0.1` the old code is `v5.0.0`, so the slower packing is the new normal and the accept line no longer matches.

## The runner across three projects

One dedicated machine, `freight-perf-01`, runs all three release comparisons one after another (three jobs, each with `runs-on: [self-hosted, freight-perf-01]`, and `concurrency` so two never run at once). The publishing job `needs` all three. Each project's run builds its own two environments, so a pin change in `tariff/uv.lock` affects only the tariff comparison.

## What this example shows

- A requirement can set the percentage (5%, NFR-PERF-22), a time limit and a memory limit; each line cites it.
- Many benchmarks make the Bonferroni correction essential; more rounds are decided in advance, never after a result.
- A deliberate slowdown is the product owner's decision, recorded for one release only.
- Memory is gated only where a requirement states it.
