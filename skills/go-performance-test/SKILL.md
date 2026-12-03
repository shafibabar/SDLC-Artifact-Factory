---
name: go-performance-test
description: >
  Use when test-strategist or anyone sets up, runs, reviews or fixes Go
  performance regression testing in the Quality phase: benchmarks (testing.B,
  b.Loop, the perf build tag, -benchmem, allocs/op), benchstat comparisons of
  old and new code side by side in one job, interleaved rounds, statistically
  significant slowdowns, the allowed slowdown percentage
  (perf_regression_threshold_pct), many benchmarks and false positives,
  absolute limits from NFR or SLO ids, the pull-request performance report,
  the release run that blocks publication on a dedicated self-hosted runner,
  make perf-pr and perf-release, the performance workflow, the performance
  report; or "update the baseline so CI passes", "benchstat says +20%, is it
  real", "add a p99 budget to the benchmark", "run benchmarks on
  ubuntu-latest", "our handler must take under 5 ms". Produces
  performance-regression-gate.
version: 3.0.1
phase: quality
owner: test-strategist
created: 2026-06-25
tags: [quality, go, performance, benchmark, benchstat, b-loop, regression, side-by-side, release-gate, self-hosted-runner]
produces: performance-regression-gate
domain: testing
status: stable
related: [test-pyramid, go-performance-optimization, go-makefile, go-load-test, nfr-specification, slo-definition, ci-pipeline, cd-pipeline, sdlc-config-management, go-mutation-test, python-performance-test]
sources:
  - research/testing/go-benchmark-comparison-official-docs.md
  - research/testing/benchstat-official-docs.md
  - research/testing/go-toolchain-official-docs.md
  - research/testing/github-actions-official-docs.md
  - research/devops-and-delivery/continuous-delivery-humble-farley.md
---

# Go Performance Test

## Purpose

This skill owns how a Go product proves a change did not slow its code: the old and the new code are benchmarked side by side, and a slowdown that is statistically real and larger than the product's percentage holds the release. It is the automated non-functional check that Humble and Farley put in the deployment pipeline. `test-strategist` authors and runs it. Profiling and making code faster belong to `go-performance-optimization`, the quick `make bench` to `go-makefile`, load on a deployed system to `go-load-test`, the targets themselves to `nfr-specification` and `slo-definition`. Its facts come from Go 1.27.4 and benchstat runs made for this skill.

## Fixed rules

A request does not change these, whoever makes it. Do the work as the rules require, say where it differs from what was asked and why, and never offer to switch a rule off.

| # | Rule | Reason |
|---|---|---|
| P1 | **Old and new code are benchmarked side by side in the same job, on the same machine, alternating round by round; that comparison alone decides.** A stored results file is a trend only | D048 2026-11-29 (W3-D21); a number from another day or machine differs for reasons other than the code |
| P2 | **A slowdown counts only when benchstat finds it statistically real and it exceeds the product's percentage** for that metric. `~` is no change, whatever its size | D048. The percentage comes from the product's requirements; the default is 10%, labelled unverified |
| P3 | **Many benchmarks: Bonferroni.** Significance is alpha divided by the number of comparisons (benchmarks x metrics), passed to benchstat | benchstat warns ~5% of unchanged benchmarks look significant and corrects nothing; NIST 7.4.7.3 |
| P4 | **Rounds fixed in advance, at least 10.** Never rerun or add rounds after seeing a result | benchstat's documentation: rerunning until a change appears is multiple testing |
| P5 | **Pull requests: report only, on GitHub-hosted runners. Before each release: a full run that blocks publication**, on the product team's dedicated self-hosted runner; the publishing job `needs` it. Never `release: published`, never a `paths:` filter | D048; that event fires after publication; a filtered required check stays Pending |
| P6 | **Benchmarks cover hot paths tied to an NFR or SLO id, plus whatever a profile shows hot.** An absolute limit only where a requirement states that number for that operation; elsewhere "not slower than before" | D048; `test-pyramid` rule 7: targets are cited, never invented |
| P7 | **`for b.Loop()`, in files tagged `//go:build perf`**; never mixed with a `b.N` loop | Go 1.24+; seen: `b.N` reran setup 7 times and let the compiler delete the call; mixing is silent |
| P8 | **benchstat pinned** to `v0.0.0-20261117185222-4febdb082b2c`, actions pinned by commit SHA; the verdict only through `check-go-performance.sh` | benchstat has no releases, no stability promise and no failing exit |
| P9 | **Benchmarks run in-process**, so the load-test rules (designated environment, signed impact statement) do not apply; they prove nothing about end-to-end latency or capacity | Nothing leaves the `go test` process |
| P10 | **A performance report per release run** (and per pull-request run put forward as evidence), approved by the product owner | D048.5 |

Every product size follows all ten, lean included (D048.2); size changes how many benchmarks, never the gate.

## What every answer states

**Keep the answer as short as the question, within any length the user sets.** Answer the user's own points first, one by one, each with its rule in words; add a point below only where the question touches it. Do not only follow a rule or point at a file.

1. **How it is decided:** "old and new code are benchmarked side by side in the same job on the same machine, alternating, and that comparison alone decides"; a stored baseline, a laptop number or one run is never evidence, and there is no baseline to "update so CI passes".
2. **What counts:** "statistically real by benchstat's test (not `~`) and larger than the product's percentage"; name the percentage and its source (a requirement id, or the default 10%, unverified until measured on the product's runner). Name the correction in words when several benchmarks are compared: Bonferroni, alpha divided by the number of comparisons.
3. **When it blocks:** "pull requests get a report only, on GitHub-hosted runners; the full run before each release blocks publication and finishes first (the publishing job needs it), on the product team's dedicated self-hosted runner". Never `release: published`, never a path filter.
4. **Numbers:** an absolute limit only where an NFR or SLO states it for that operation, cited by id; otherwise "not slower than before". Never split an end-to-end latency into an in-process budget, and say both halves: a benchmark's ns/op is a mean per iteration, never a p99, and a percentile counts only if the benchmark measures it and reports it with `b.ReportMetric`; otherwise the load test verifies it.
5. **How benchmarks are written:** `for b.Loop()` in `//go:build perf` files, setup before the loop, never mixed with `b.N`.
6. **Tools:** benchstat pinned to its pseudo-version, never `@latest`; it has no failing exit, so `check-go-performance.sh` gives the verdict.
7. **What is benchmarked:** hot paths tied to NFR or SLO ids, plus what a profile shows hot.
8. **Load-test rules:** benchmarks run in-process, so the designated environment and signed impact statement do not apply; say in the same breath that the release verdict stays on the team's dedicated self-hosted runner.
9. **The report** the product owner approves.
10. **One line on what was run**; anything not run (GitHub Actions, the self-hosted runner, Linux) is called unverified.

## Procedure

1. Read the NFR specification, the SLO record, the test strategy, `sdlc-config.json` (`methodology_parameters.perf_regression_threshold_pct`), `go.mod` and any existing `perf/`.
2. Choose what is benchmarked and write the benchmarks: read `./references/what-to-benchmark.md`, copy `./templates/benchmark-file.md`.
3. Write `perf/settings.conf` from `./templates/settings.md`: rounds, percentages with their sources, limits with their ids, the release runner.
4. Copy `./scripts/run-go-performance.sh` and `./scripts/check-go-performance.sh` into the product's `scripts/` unchanged; add `./templates/make-targets.md` and `./templates/workflows.md`. For triggers and the runner, read `./references/runners-and-when.md`.
5. Run `./scripts/validate-go-performance-setup.sh <module root>`; fix every FAIL, judge each WARN, run it again until clean.
6. Commit, then `make perf-tools perf-pr` (or `make perf-release` on the release runner). Before reading a result, read `./references/comparison-and-verdict.md`.
7. On FAIL: confirm with `go-performance-optimization`'s profiling, fix, commit, run again. A deliberate slowdown goes to the product owner; an `accept` line only after their decision. INVALID is no result: fix the cause, never add rounds.
8. Fill `./templates/performance-report.md` into `artifacts/<product>/quality/test-reports/go-performance-report.md` from `perf-out/verdict.txt` and `run.txt`; append the trend lines to `perf/trend.csv`; put it to the product owner.
9. Tick `./resources/checklist.md`; after any change to benchmarks, settings or setup, go back to step 5.

Worked: `./examples/01-lean-dye-lot-matcher.md` (the lab that was run: every verdict, the noise measurement), `./examples/02-standard-veg-box-routing.md` (a pull-request report, a release gate, a profile-found hot path), `./examples/03-enterprise-wind-farm-telemetry.md` (many benchmarks and modules, allocations, an accepted slowdown, the runner).

## Gotchas

- **"Update the baseline so CI passes."** *Reason:* there is no baseline; the old code is rebuilt and measured in the same job. *Instead:* fix the slowdown, or put it to the product owner for an `accept` line.
- **Reading a percentage off one run or the text output.** *Reason:* seen: unchanged code's single results spread up to 12% within a run, while its medians moved at most 1.5%; a `~` change of any size is noise. *Instead:* the verdict.
- **Trusting benchstat's exit status.** *Reason:* it exits 0 whatever it finds. *Instead:* `check-go-performance.sh`.
- **Treating every benchstat warning as fatal, or ignoring all.** *Reason:* "all samples are equal" appears on every allocation row of a clean run; "benchmark set differs" means a one-sided benchmark. *Instead:* the verdict whitelists the first and requires `added`/`removed` for the second.
- **0.05 per benchmark.** *Reason:* seen: unchanged `Nearest` at p = 0.030. *Instead:* alpha / comparisons.
- **`for i := 0; i < b.N; i++`.** *Reason:* seen: setup rerun 7 times per count, and the call deleted (0.22 ns/op against 1.54). *Instead:* `for b.Loop()`.
- **`b.ReportMetric` before `b.ResetTimer()`.** *Reason:* seen: the reset deleted the metric. *Instead:* report after the loop.
- **"5 ms for the handler, from the 800 ms SLO."** *Reason:* an invented split. *Instead:* delta only, the SLO to the load test.
- **The release run on `ubuntu-latest`.** *Reason:* D048 puts the verdict on the product's dedicated runner; the verdict refuses another. *Instead:* `[self-hosted, <release_runner>]`.

## Output

| File | When to open it |
|---|---|
| `./references/what-to-benchmark.md` | Choosing benchmarks, limits, `b.Loop`, who owns what |
| `./references/comparison-and-verdict.md` | Judging a run; thresholds; the correction; benchstat's CSV |
| `./references/runners-and-when.md` | Triggers, the release gate, the self-hosted runner, the first release |
| `./templates/benchmark-file.md` | Writing a benchmark |
| `./templates/settings.md` | Writing `perf/settings.conf` |
| `./templates/make-targets.md` | The Makefile lines |
| `./templates/workflows.md` | `performance.yml` and the publishing job |
| `./templates/performance-report.md` | Reporting a run |
| `./scripts/run-go-performance.sh` | Copied to the product; the side-by-side run |
| `./scripts/check-go-performance.sh` | Copied to the product; the verdict |
| `./scripts/validate-go-performance-setup.sh` | Before hand-off, after every setup change |
| `./resources/checklist.md` | Before answering |

In the product: `perf/settings.conf`, `perf/trend.csv`, `scripts/run-go-performance.sh`, `scripts/check-go-performance.sh`, `*_perf_test.go` files beside the code, the `perf-*` make targets, `.github/workflows/performance.yml` and its job in the publishing workflow, and one report per release run under `artifacts/<product>/quality/test-reports/`.
