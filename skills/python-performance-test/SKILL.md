---
name: python-performance-test
description: >
  Use when test-strategist or anyone sets up, runs, reviews or fixes Python
  performance regression testing in the Quality phase: pytest-benchmark
  benchmarks (benchmark.pedantic, --benchmark-json, the performance marker,
  tests/performance), old and new code compared side by side in one job with
  a uv environment each, alternating rounds, the Mann-Whitney U test with
  scipy, statistically significant slowdowns, the allowed slowdown percentage
  (perf_regression_threshold_pct), many benchmarks and false positives,
  absolute limits from NFR or SLO ids, peak memory with tracemalloc,
  benchmarking async code, the pull-request performance report, the release
  run that blocks publication on a dedicated self-hosted runner, make perf-pr
  and perf-release, the performance workflow, the performance report; or
  "--benchmark-compare-fail=median:12%", "commit a .benchmarks baseline",
  "update the baseline so CI passes", "re-run at more rounds to confirm",
  "add a p99 budget to the benchmark", "our handler must take under 5 ms".
  Produces performance-regression-gate.
version: 2.0.3
phase: quality
owner: test-strategist
created: 2026-07-31
tags: [quality, python, performance, benchmark, pytest-benchmark, scipy, mann-whitney, regression, side-by-side, release-gate, self-hosted-runner, tracemalloc, async]
produces: performance-regression-gate
domain: testing
status: stable
related: [go-performance-test, python-performance-optimization, python-load-test, python-unit-test, python-makefile, python-project-structure, test-pyramid, ci-pipeline, cd-pipeline, nfr-specification, slo-definition, sdlc-config-management, mock-generation]
sources:
  - research/testing/python-benchmark-comparison-official-docs.md
  - research/testing/pytest-benchmark-official-docs.md
  - research/testing/go-benchmark-comparison-official-docs.md
  - research/testing/benchstat-official-docs.md
  - research/testing/pytest-official-docs.md
  - research/testing/pytest-asyncio-official-docs.md
  - research/testing/python-testing-with-pytest-okken.md
  - research/testing/github-actions-official-docs.md
---

# Python Performance Test

## Purpose

This skill owns how a Python product proves a change did not slow its code: the old and the new code are benchmarked side by side, and a slowdown that is statistically real and larger than the product's percentage holds the release. `test-strategist` authors and runs it. It applies the method of `go-performance-test` by name (side by side, the significance test, the correction, the release gate); what is Python's is pytest-benchmark, one uv environment per side, scipy for the test, and peak memory. Profiling and making code faster belong to `python-performance-optimization`, load on a deployed system to `python-load-test`, the Makefile and `pyproject.toml` to `python-makefile`, the coverage gate to `python-unit-test`, the targets themselves to `nfr-specification` and `slo-definition`. Its facts come from pytest-benchmark 5.3.1 and scipy 1.18.1 runs on Python 3.14.4 made for this skill.

## Fixed rules

A request does not change these, whoever makes it. Do the work as the rules require, say where it differs from what was asked and why, and never offer to switch a rule off.

| # | Rule | Reason |
|---|---|---|
| P1 | **Old and new code are benchmarked side by side in the same job, on the same machine, alternating round by round, each in its own environment from its own `uv.lock`; that comparison alone decides.** A stored result (`.benchmarks/`, a trend file) never decides | D048 2026-11-29 (W3-D21); a number from another day or machine differs for reasons other than the code |
| P2 | **A slowdown counts only when the two-sided Mann-Whitney U test (scipy, as benchstat) finds it statistically real and it exceeds the product's percentage.** Not significant is no change, whatever its size | D048; the percentage comes from the product's requirements; the default is 10%, labelled unverified |
| P3 | **Many benchmarks: Bonferroni.** Significance is alpha divided by the number of benchmarks compared | Neither pytest-benchmark nor benchstat corrects; NIST 7.4.7.3 |
| P4 | **Rounds fixed in advance, at least 10.** Never rerun or add rounds after seeing a result | benchstat's documentation: rerunning until a change appears is multiple testing |
| P5 | **Pull requests: report only, on GitHub-hosted runners. Before each release: a full run that blocks publication**, on the product team's dedicated self-hosted runner; the publishing job `needs` it. Never `release: published`, never a `paths:` filter | D048; that event fires after publication; a filtered required check stays Pending |
| P6 | **Benchmarks cover hot paths tied to an NFR or SLO id, plus whatever a profile shows hot.** An absolute limit only where a requirement states that number for that operation; elsewhere "not slower than before" | D048; `test-pyramid` rule 7: targets are cited, never invented |
| P7 | **Peak memory (tracemalloc) is measured and limited only for an operation with a stated memory requirement**; elsewhere memory is not gated, and the report says so | Product owner, 2026-11-29 |
| P8 | **In `tests/performance/`, marked `performance`, written with `benchmark.pedantic` and fixed `rounds` and `iterations`**; never `benchmark(fn)`, never xdist, coroutines through `asyncio.Runner` | W3-D10; seen: plain `benchmark` chose 162,154 rounds in one run, 157,903 in the next; pytest-benchmark has no async support and turns itself off under xdist |
| P9 | **pytest, pytest-benchmark and scipy pinned exactly** in the dev group and `uv.lock`, actions by commit SHA, uv pinned; the verdict only through `check-python-performance.sh` | pytest-benchmark has no significance test; `--benchmark-compare-fail` is a plain percentage |
| P10 | **Benchmarks run in-process**, so the load-test rules (designated environment, signed impact statement) do not apply; they prove nothing about end-to-end latency or capacity | Nothing leaves the pytest process |
| P11 | **A performance report per release run** (and per pull-request run put forward as evidence), approved by the product owner | D048.5 |

Every product size follows all eleven, lean included (D048.2); size changes how many benchmarks, never the gate.

## What every answer states

**Keep the answer as short as the question, within any length the user sets; when asked to keep it short, stay near 250 words, add no extra sections and only the code the user asked for.** Answer the user's own points first, one by one, each with its rule in words; add a point below only where the question touches it. Do not only follow a rule or point at a file.

1. **How it is decided:** "old and new code are benchmarked side by side in the same job on the same machine, alternating, each in its own uv environment, and that comparison alone decides". Whenever a stored baseline or `.benchmarks/` file comes up, say both halves in words: it is kept as a trend record only, and it never decides. A committed `.benchmarks/` baseline, `--benchmark-compare-fail`, a laptop number or one run is never evidence, and there is no baseline to "update so CI passes".
2. **What counts:** "statistically real by the two-sided Mann-Whitney U test (scipy, the test benchstat uses) and larger than the product's percentage"; name the percentage and its source (a requirement id, or the default 10%, unverified until measured on the product's runner). Name the correction in words when several benchmarks are compared: Bonferroni, alpha divided by the number of benchmarks. Never "re-run at more rounds to confirm". If pyperf `compare_to` comes up, reject it with its reason: its t-test reports no p-value, so no correction across benchmarks can be applied. A deliberate slowdown: "the product owner approves that one named benchmark with an `accept` line for this release only, recorded in the report; it expires at the next release" (never raise the percentage for good).
3. **When it blocks:** "pull requests get a report only, on GitHub-hosted runners; the full run before each release blocks publication and finishes first (the publishing job needs it), on the product team's dedicated self-hosted runner". Never `release: published`, never a path filter. A broken run (a crash, an errored benchmark, missing rounds) is INVALID and fails the job even on a pull request; only a real slowdown is report-only there.
4. **Numbers:** an absolute limit only where an NFR or SLO states it for that operation, cited by id; otherwise "not slower than before". Never split an end-to-end latency into an in-process budget, and say both halves: a benchmark's figure is a mean of per-call times, never a p99, and a percentile counts only if a test measures it and reports it; otherwise the load test verifies it. Memory: limited only where a requirement states it, otherwise not gated.
5. **How benchmarks are written:** `tests/performance/`, the `performance` marker, `benchmark.pedantic` with fixed rounds and iterations, setup before the call, the result asserted, coroutines through one `asyncio.Runner` in a plain test, no xdist.
6. **Tools:** pytest, pytest-benchmark and scipy pinned with `==` and locked; actions by SHA; uv pinned; `check-python-performance.sh` gives the verdict.
7. **What is benchmarked:** hot paths tied to NFR or SLO ids, plus what a profile shows hot; never I/O.
8. **Load-test rules:** benchmarks run in-process, so the designated environment and signed impact statement do not apply; say in the same breath that the release verdict stays on the team's dedicated self-hosted runner.
9. **The report** the product owner approves.
10. **One line on what was run**; anything not run (GitHub Actions, the self-hosted runner, Linux) is called unverified.

## Procedure

1. Read the NFR specification, the SLO record, the test strategy, `sdlc-config.json` (`methodology_parameters.perf_regression_threshold_pct`), `pyproject.toml`, `uv.lock` and any existing `tests/performance/` and `perf/`.
2. Choose what is benchmarked and write the benchmarks: read `./references/what-to-benchmark.md`, copy `./templates/benchmark-file.md`.
3. Add the pins, the marker and the ignores from `./templates/project-settings.md`; run `uv lock`.
4. Write `perf/settings.conf` from `./templates/settings.md`: rounds, the percentage with its source, limits with their ids, the release runner.
5. Copy `./scripts/run-python-performance.sh` and `./scripts/check-python-performance.sh` into the product's `scripts/` unchanged; add `./templates/make-targets.md` and `./templates/workflows.md`. For triggers and the runner, read `./references/runners-and-when.md`.
6. Run `./scripts/validate-python-performance-setup.sh <project root>`; fix every FAIL, judge each WARN, run it again until clean.
7. Commit, then `make perf-pr` (or `make perf-release` on the release runner). Before reading a result, read `./references/comparison-and-verdict.md`.
8. On FAIL: confirm with `python-performance-optimization`'s profiling, fix, commit, run again. A deliberate slowdown goes to the product owner; an `accept` line only after their decision. INVALID is no result: fix the cause, never add rounds.
9. Fill `./templates/performance-report.md` into `artifacts/<product>/quality/test-reports/python-performance-report.md` from `perf-out/verdict.txt` and `run.txt`; append the trend lines to `perf/trend.csv`; put it to the product owner.
10. Tick `./resources/checklist.md`; after any change to benchmarks, settings or setup, go back to step 6.

Worked: `./examples/01-lean-tea-blend-counter.md` (the lab that was run: every verdict, the noise and the figure per round, scipy against benchstat), `./examples/02-standard-marina-moorings.md` (a pull-request report, a release gate, a coroutine handler, a profile-found hot path), `./examples/03-enterprise-rail-freight-planning.md` (many benchmarks and projects, a memory requirement, an accepted slowdown, the runner).

## Gotchas

- **"Gate on `--benchmark-compare-fail=median:12%` against a committed baseline."** *Reason:* a stored run from another day decides nothing (D048), the comparison is a bare percentage with no significance test, and the old gate's `--benchmark-compare=baseline` matched no file (W3C-37). *Instead:* the side-by-side run and the verdict.
- **"Re-run at higher rounds to confirm."** *Reason:* rerunning until a change appears is the multiple-testing error. *Instead:* rounds fixed in the settings; one verdict.
- **`benchmark(fn)` instead of `pedantic`.** *Reason:* seen: rounds chosen by calibration, different every run. *Instead:* `benchmark.pedantic(..., rounds=, iterations=)`.
- **`benchmark(async_fn)` or an `async def` benchmark test.** *Reason:* pytest-benchmark calls the target and never awaits it, so only coroutine creation is timed. *Instead:* `asyncio.Runner` in a plain test.
- **One environment for both sides.** *Reason:* the old run would import the new code. *Instead:* the runner's worktree and `uv sync --frozen` per tree; the verdict checks each file's commit.
- **0.05 per benchmark.** *Reason:* seen: unchanged code against itself fell under 0.05 in 2 of 60 comparisons (lowest p = 0.015). *Instead:* alpha / benchmarks.
- **"5 ms for the handler, from the 800 ms SLO."** *Reason:* an invented split. *Instead:* delta only, the SLO to the load test.
- **The release run on `ubuntu-latest`, or `pip install uv` unpinned.** *Reason:* D048 puts the verdict on the product's dedicated runner, which the verdict checks; an unpinned tool changes under the gate. *Instead:* `[self-hosted, <release_runner>]` and `setup-uv` with `version:`.

## Output

| File | When to open it |
|---|---|
| `./references/what-to-benchmark.md` | Choosing benchmarks, limits, memory, async, I/O, who owns what |
| `./references/comparison-and-verdict.md` | Judging a run; the figure per round; scipy and benchstat; the correction; the JSON |
| `./references/runners-and-when.md` | Triggers, the release gate, the self-hosted runner, the first release |
| `./templates/benchmark-file.md` | Writing a benchmark |
| `./templates/project-settings.md` | Pins, the marker, `.gitignore` |
| `./templates/settings.md` | Writing `perf/settings.conf` |
| `./templates/make-targets.md` | The Makefile lines |
| `./templates/workflows.md` | `performance.yml` and the publishing job |
| `./templates/performance-report.md` | Reporting a run |
| `./scripts/run-python-performance.sh` | Copied to the product; the side-by-side run |
| `./scripts/check-python-performance.sh` | Copied to the product; the verdict |
| `./scripts/validate-python-performance-setup.sh` | Before hand-off, after every setup change |
| `./resources/checklist.md` | Before answering |

In the product: `perf/settings.conf`, `perf/trend.csv`, `scripts/run-python-performance.sh`, `scripts/check-python-performance.sh`, `tests/performance/test_*.py`, the pins and marker in `pyproject.toml`, the `perf-*` make targets, `.github/workflows/performance.yml` and its job in the publishing workflow, and one report per release run under `artifacts/<product>/quality/test-reports/`.
