# What to Benchmark, and How to Write It

Self-contained. Read when choosing which functions get a benchmark, when writing or reviewing a benchmark file, or when someone proposes a number ("5 ms", "32 allocations") as a limit.

## Choosing what is benchmarked

The product owner's rule (D048, 2026-11-29): benchmarks cover

1. **the hot paths tied to a stated requirement**: a function on the path of an NFR row (`nfr-specification`) or an SLO (`slo-definition`), named by its id; and
2. **anything a profile shows to be hot**: a CPU or allocation profile (`go-performance-optimization` owns profiling) that puts a function near the top. Record the profile's date and what it was taken under in the benchmark's comment.

Nothing else needs one. A benchmark for code that is neither adds run time and another comparison to the multiple-comparison correction (see `./comparison-and-verdict.md`), which makes every other benchmark slightly harder to flag.

Procedure:

1. List the NFR and SLO rows that concern speed or resource use. For each, name the in-process functions on its path that the product's own code runs (parsing, matching, pricing, serialising, validating). Network, database and middleware time are not in-process: they belong to the load test.
2. Add the functions a profile shows hot, with the profile's reference.
3. Write one benchmark per function, with a table of named sub-benchmarks (`b.Run`) where the input size or shape changes the cost; benchstat compares each name separately, so a slowdown in one case is not averaged away by another.
4. For each benchmark, decide: **delta only** (the default: "not slower than before"), or **an absolute limit**, only where a requirement states a number for that very operation in-process.

## Absolute limits are cited, never invented

`test-pyramid` rule 7: targets are cited, never invented. An absolute limit needs a requirement that states it for this operation, and the `limit` line in `perf/settings.conf` names that id; the verdict script refuses a limit without one.

- **An end-to-end latency is not an in-process limit.** "p95 under 300 ms at the API" covers network, the mesh, middleware, the database and the handler. Dividing it into a handler budget ("5 ms for the logic") invents a number nobody agreed. Benchmark the handler as delta only, and leave the 300 ms to the load test (`go-load-test`), which measures the deployed system.
- **No requirement, no number.** If the product owner wants an absolute limit on a function, it goes into the NFR specification first, with its id; then the `limit` line cites it.
- **Allocation counts are the same.** "At most 32 allocations per request" is a limit only if a requirement says so; otherwise allocations are judged as a change against the old code (`max_increase allocs/op`).
- **A Go benchmark reports no percentile.** It reports the mean time per iteration (ns/op) for each run; benchstat reports the median of those means across runs. A "p99" from a benchmark is not measured unless the benchmark records it itself and reports it with `b.ReportMetric` after the loop, and even then it is the p99 of one in-process call, not of a request.

## How a benchmark file is written

- **The `perf` build tag.** Every benchmark lives in a `_test.go` file whose first line is `//go:build perf` (decision W3-D10: slow suites are selected by build tag, not by file location). Untagged files still compile under `-tags perf` (tags only add files), so the ordinary unit tests in the package keep running and the benchmarks do not run in `go test ./...`.
- **`for b.Loop()`** (Go 1.24 and later; the module's `go` line at 1.24 or above). What this skill's lab saw on Go 1.27.4:
  - the setup before the loop is not timed, and the benchmark function runs **once per `-count`**; in the older `for i := 0; i < b.N; i++` style it ran **seven times** per count while Go ramped up `b.N`, repeating the setup each time;
  - the loop body is kept alive: a pure call measured 1.54 ns/op under `b.Loop` and 0.22 ns/op under `b.N`, where the compiler had removed the call;
  - this applies only to calls written inside the braces of a loop whose condition is exactly `b.Loop()`.
- **Never mix `b.Loop()` with a `b.N` loop.** Go accepted it silently: the extra `b.N` loop ran after the timer stopped, measured nothing, and the result looked normal. The setup validator fails it.
- **`b.ReportMetric` after the loop.** `b.ResetTimer()` deletes metrics reported earlier: a metric reported before a reset was missing from the output in the lab, and the same metric reported after the loop appeared.
- **Allocations.** The runner always passes `-benchmem`, so `B/op` and `allocs/op` are measured for every benchmark; `b.ReportAllocs()` is not needed for the gate.
- **Deterministic inputs.** Build fixtures from fixed data (no random seed, no clock, no network, no file outside `testdata/`), so the old and the new code measure the same work.

Copy `../templates/benchmark-file.md` to start a file.

## Who owns what (stated once)

| Question | Skill |
|---|---|
| Did this change slow the code, side by side against the old code, and does the release wait? | `go-performance-test` (this skill) |
| Where is the time going, and how is it made faster (profiles, allocation technique)? | `go-performance-optimization` |
| A quick, single, unreplicated benchmark run while developing (`make bench`) | `go-makefile` |
| Do the deployed system's stated targets hold under load? | `go-load-test` |

Benchmarks run **in-process**, inside `go test`, against the product's own functions. They send no load to any system, so the load-test rules (the designated performance environment, the signed impact statement, the indicative tier) do not apply to them.
