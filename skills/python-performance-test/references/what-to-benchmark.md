# What to Benchmark, and How to Write It

Self-contained. Read when choosing which functions get a benchmark, when writing or reviewing a benchmark file, or when someone proposes a number ("5 ms", "2 MB") as a limit.

## Choosing what is benchmarked

The product owner's rule (D048, 2026-11-29): benchmarks cover

1. **the hot paths tied to a stated requirement**: a function on the path of an NFR row (`nfr-specification`) or an SLO (`slo-definition`), named by its id; and
2. **anything a profile shows to be hot**: a py-spy, scalene or cProfile profile (`python-performance-optimization` owns profiling) that puts a function near the top. Record the profile's date and what it was taken under in the benchmark's comment.

Nothing else needs one. A benchmark for code that is neither adds run time and another comparison to the Bonferroni correction (`./comparison-and-verdict.md`), which makes every other benchmark slightly harder to flag.

Procedure:

1. List the NFR and SLO rows that concern speed or memory. For each, name the in-process functions on its path that the product's own code runs (parsing, matching, pricing, serialising, validating, a command handler's logic). Network, database, broker and middleware time are not in-process: they belong to the load test.
2. Add the functions a profile shows hot, with the profile's reference.
3. Write one benchmark per function, parametrized by name where the input size or shape changes the cost; each name is compared separately, so a slowdown in one case is not averaged away by another.
4. For each benchmark, decide: **delta only** (the default: "not slower than before"), or **an absolute limit**, only where a requirement states a number for that very operation in-process.

## Absolute limits are cited, never invented

`test-pyramid` rule 7: targets are cited, never invented. A `limit` line in `perf/settings.conf` names the requirement id; the verdict refuses a limit without one.

- **An end-to-end latency is not an in-process limit.** "p95 under 300 ms at the API" covers network, the mesh, middleware, the database and the handler. Dividing it into a handler budget ("5 ms for the logic") invents a number nobody agreed. Benchmark the handler as delta only and leave the 300 ms to the load test (`python-load-test`), which measures the deployed system.
- **No requirement, no number.** If the product owner wants an absolute limit on a function, it goes into the NFR specification first, with its id; then the `limit` line cites it.
- **A benchmark reports no percentile.** Each round's figure is the mean of that round's per-call times, and the verdict compares the median of those figures on each side. A "p99" from a benchmark is not measured; a percentile counts only if a test measures it and reports it, and then it is the p99 of one in-process call, not of a request. Otherwise the load test verifies it.

## Memory: gated only where a requirement states it

Product owner, 2026-11-29: peak memory is measured and limited **only for an operation with a stated memory requirement**; everywhere else memory is not gated, and every report says so.

- Measure it once per round, **outside** the timed rounds (tracing slows every allocation): `tracemalloc.start()`, `tracemalloc.reset_peak()`, one call, `tracemalloc.get_traced_memory()[1]`, `tracemalloc.stop()`; store it as `benchmark.extra_info["peak_bytes"]`. The template's `peak_bytes` helper does this.
- The `memory_limit` line names the benchmark, the bytes and the requirement id. The verdict compares the largest peak over the new rounds with it; in the lab the unchanged code peaked at 24,928 bytes in every round, and the changed code at 257,736 to 259,848.
- tracemalloc counts memory Python allocates through its allocators; memory a C extension allocates by itself is not traced. A requirement about a process's resident memory belongs to the load test.
- pytest-benchmark has no allocation counter, so there is no Python equivalent of Go's `allocs/op`; allocation-reduction technique belongs to `python-performance-optimization`.

## How a benchmark file is written

- **Where:** `tests/performance/test_*.py`, each file with `pytestmark = pytest.mark.performance` and the marker registered (decision W3-D10: slow suites are selected by marker). The folder keeps benchmarks out of the coverage gate (`--skip-suite performance`); the marker is how the runner selects them. Never `tests/benchmarks/`.
- **`benchmark.pedantic(fn, args=..., rounds=20, iterations=N, warmup_rounds=2)`, never `benchmark(fn)`.** pytest-benchmark 5.3.1 calibrates `benchmark(fn)` from the measured speed, so its rounds and iterations change between runs; in the lab the same plain benchmark ran 162,154 rounds in one run and 157,903 in another. Only `pedantic` fixes them, so the old and the new code time the same work. The verdict refuses a run whose rounds or iterations differ.
- **Setup before the call, result asserted after it.** Building fixtures, catalogues or envelopes happens before `benchmark.pedantic`; only the measured function is inside it. Assert the returned value: a benchmark that computes the wrong answer fast is worthless.
- **Coroutines:** pytest-benchmark has no async support; it calls the target and times the call, so `benchmark(async_fn)` would time only the creation of a coroutine object. Use a plain (not `async def`) test, one `asyncio.Runner` for the whole test, and time `lambda: runner.run(coro_fn(...))`: the loop's start-up is outside the timing, each timed call runs the coroutine to completion. Never inside an `async def` test, whose loop is already running (Python's documentation: `Runner.run` cannot be called then).
- **Throughput:** time the whole batch and read per-call time or `ops` from it; never time one element and multiply, because per-element overhead is part of the cost.
- **Deterministic inputs:** fixed data (no random seed, clock, network, database or file outside the repository), so the old and the new code measure the same work.

## What is never benchmarked here

| Not a benchmark | Why | Belongs to |
|---|---|---|
| A real database query | Network, pool and planner variance dominate | `python-load-test` |
| A produce to the message broker | Broker acknowledgement and batching are not the code's cost | `python-load-test` |
| An object-store or third-party API call | Wholly outside the process | `python-load-test` |
| A full HTTP request through the web framework | Middleware, mTLS and real I/O: the system's latency, not a unit | `python-load-test` |

A command handler is benchmarked with an in-memory double for its repository port (`mock-generation`), so the timed call is business logic only.

## Who owns what (stated once)

| Question | Skill |
|---|---|
| Did this change slow the code, side by side against the old code, and does the release wait? | `python-performance-test` (this skill) |
| The method itself (side by side, the test, the correction, the release gate) | `go-performance-test`, which this skill follows by name |
| Where is the time going, and how is it made faster? | `python-performance-optimization` |
| The Makefile, `pyproject.toml`, the coverage gate | `python-makefile`, `python-unit-test` |
| Do the deployed system's stated targets hold under load? | `python-load-test` |

Benchmarks run **in-process**, inside pytest, against the product's own functions. They send no load to any system, so the load-test rules (the designated performance environment, the signed impact statement, the indicative tier) do not apply to them.
