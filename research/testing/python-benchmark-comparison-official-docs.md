# Python Benchmark Comparison in CI: Official Documentation and Source
**Authors:** The Go project (golang.org/x/perf benchmath) and Austin Clements (github.com/aclements/go-moremath, the statistics library benchmath imports); the pytest-benchmark project (ionelmc/pytest-benchmark); the pyperf project (psf/pyperf); the pytest-asyncio project; the Python Software Foundation (docs.python.org, CPython source); Astral (docs.astral.sh/uv, astral-sh/setup-uv); GitHub (actions/setup-python)
**Domain:** Testing (performance, Python); issue #1500 companion to `go-benchmark-comparison-official-docs.md`

Accessed 2026-11-29. Nothing was installed or run; source files were downloaded as text and read, docs pages were fetched. This note does not repeat `benchstat-official-docs.md` (output shape, at least 10 runs, `~`), `go-benchmark-comparison-official-docs.md` (benchstat CSV, `-alpha`/`-confidence` flags, interleaving, Bonferroni/Holm, `p=` formatting, SHA pinning per GitHub's secure-use page), `pytest-benchmark-official-docs.md` (storage, `--benchmark-compare` matching, `field:N%` fail expressions, no-baseline gap, xdist disabling, `pedantic` signature) or `pytest-asyncio-official-docs.md` (modes, loop scopes); it extends them.

Versions and sources:
- benchmath, read at the pinned commit `4febdb082b2ce2a0f9f6f496698aa5a2273279b8` (= pseudo-version v0.0.0-20261117185222-4febdb082b2c), fetched by SHA, so the code is the pinned version: [ANONE] https://raw.githubusercontent.com/golang/perf/4febdb082b2ce2a0f9f6f496698aa5a2273279b8/benchmath/anone.go; [AEXACT] .../benchmath/aexact.go; [ANORM] .../benchmath/anormal.go; [SA] .../benchmath/sample.go; [MKT] .../benchmath/mktables.go; [BLD] .../cmd/benchstat/internal/benchtab/builder.go; [MAIN] .../cmd/benchstat/main.go; [GOMOD] .../go.mod.
- benchmath imports `github.com/aclements/go-moremath/stats`, **not** `golang.org/x/perf/internal/stats` [ANONE]; [GOMOD] pins `github.com/aclements/go-moremath v0.0.0-20210112150236-f10218a38794` (commit `f10218a38794e5bdebc62889bae58d4d8a458de8`). Read at that commit: [UT] https://raw.githubusercontent.com/aclements/go-moremath/f10218a38794/stats/utest.go; [UD] .../stats/udist.go; [QCI] .../stats/quantileci.go; [SMP] .../stats/sample.go; [BIN] .../stats/binomdist.go; [ND] .../stats/normaldist.go; [CH] .../mathx/choose.go; [SG] .../mathx/sign.go.
- pytest-benchmark **5.3.1** (latest on https://pypi.org/pypi/pytest-benchmark/json, uploaded 2026-11-01, Python >=3.10). Source at tag v5.3.1, base PB = https://raw.githubusercontent.com/ionelmc/pytest-benchmark/v5.3.1/src/pytest_benchmark: [PL] PB/plugin.py; [FX] PB/fixture.py; [ST] PB/stats.py; [SE] PB/session.py; [UT2] PB/utils.py; [CLI] PB/cli.py; [TM] PB/timers.py.
- pyperf **2.11.0** (https://pypi.org/pypi/pyperf/json, 2026-11-08; tag commit `bb4d86e667d207d3236765a4009e7c11dd428508`): [PPC] https://raw.githubusercontent.com/psf/pyperf/2.11.0/pyperf/_compare.py; [PPU] .../pyperf/_utils.py.
- pytest-asyncio 1.5.0 (as in the existing note): [PAC] https://pytest-asyncio.readthedocs.io/en/stable/concepts.html; how-to index https://pytest-asyncio.readthedocs.io/en/stable/how-to-guides/index.html.
- Python 3.14 docs (page footer "3.14.10"): [RUN] https://docs.python.org/3.14/library/asyncio-runner.html; [STAT] https://docs.python.org/3.14/library/statistics.html#statistics.NormalDist; [MATH] https://docs.python.org/3.14/library/math.html (`#math.erfc`, `#math.comb`, `#math.lgamma`, `#math.fsum`); [TIMEIT] https://docs.python.org/3.14/library/timeit.html#timeit.default_timer; CPython source [CPS] https://raw.githubusercontent.com/python/cpython/3.14/Lib/statistics.py.
- uv **0.13.10** (https://api.github.com/repos/astral-sh/uv/releases/latest, 2026-11-24): [UVCFG] https://docs.astral.sh/uv/concepts/projects/config/#project-environment-path; [UVENV] https://docs.astral.sh/uv/reference/environment/#uv_project_environment; [UVCLI] https://docs.astral.sh/uv/reference/cli/#uv-sync; [UVSYNC] https://docs.astral.sh/uv/concepts/projects/sync/.
- Actions: https://api.github.com/repos/actions/setup-python/releases/latest, https://api.github.com/repos/astral-sh/setup-uv/releases/latest, tag refs via `.../git/ref/tags/<tag>`; [SUV] https://raw.githubusercontent.com/astral-sh/setup-uv/v10.4.0/action.yml.

## Core Concepts

### 1. benchstat's significance test, exactly (benchmath `AssumeNothing`)
Default unit assumption is `assume=nothing`: median summary, Mann-Whitney U comparison [MAIN]. benchstat calls `assumption.Compare(baseline, new)` [BLD], which calls `stats.MannWhitneyUTest(old, new, LocationDiffers)` (two-sided) [ANONE]. The algorithm in [UT]:

1. **Inputs.** Error `ErrSampleSize` if either sample is empty. Copy and sort both; merge into one ascending list labelled 1 (old) or 2 (new); on equal values the merge takes the **new** sample's value first (`if x1[i] < x2[j]` else x2), which does not change ranks.
2. **Ranks and ties.** Walk runs of equal values in the merged list; each run of length `t` gets the average rank `(first+last)/2` (1-based). `R1` = sum of old-sample ranks. Tie vector `T` = run lengths in order (length 1 for an untied value). `hasTies` = any run longer than 1.
3. **Statistic.** `U1 = R1 - n1(n1+1)/2` (count of pairs where old > new, plus 0.5 per tied pair); `U2 = n1*n2 - U1`; `Usmall = min(U1, U2)`.
4. **Exact or normal.** Exact distribution when (no ties and n1 <= 50 and n2 <= 50) or (ties and n1 <= 25 and n2 <= 25) (`MannWhitneyExactLimit = 50`, `MannWhitneyTiesExactLimit = 25`); otherwise the normal approximation. So 30 runs per side with one tie switches to the approximation.
5. **Exact, two-sided.** If `len(T) == 1` (every value in both samples equal): `ErrSamplesEqual`. If `U1 == U2`: `p = 1` (comment: avoids double-counting the mass at the centre). Else `p = 2 * CDF(Usmall)`. No clamp to 1 is applied.
   - **No ties** [UD] `p(U)`: Mann-Whitney (1947) recurrence by dynamic programming over n <= m, `p_{n,m}(U) = (n * p_{n-1,m}(U-m) + m * p_{n,m-1}(U)) / (n+m)`, `p_{0,m}(0) = 1` (the code seeds `memo[0][0] = 1`, i.e. it computes probabilities, not counts). `CDF(U)`: 0 if U < 0; 1 if U >= n1*n2; `Ui = floor(U)`; if `Ui >= (n1*n2+1)/2` (integer division) flip to `Ui' = n1*n2 - Ui - 1` and return `1 - sum(p[0..Ui'])`, else `sum(p[0..Ui])`.
   - **Ties** [UD] `makeUmemo`: Cheung and Klotz (1997) linked-list algorithm (with Klotz 1966), counting arrangements of n1 old values among the tie groups whose `2U <= 2u`, divided by `Choose(n1+n2, n1)`. That count is the permutation distribution of U conditional on the observed tie vector. **Inference:** a Python DP over tie groups (for group k of size t_k choose r_k old members, weight `comb(t_k, r_k)`, add `r_k * midrank_k` to `2*R1`) counts the same set and gives the same value up to float rounding; it is not the source's algorithm.
6. **Normal approximation** (tie and continuity corrected) [UT]: `t = Σ (t_j³ - t_j)`; `N = n1+n2`; `μ = n1*n2/2`; `σ = sqrt(n1*n2 * ((N+1) - t/(N(N-1))) / 12)`; `σ == 0` gives `ErrSamplesEqual`; `numer = U1 - μ`, then `numer -= Sign(numer) * 0.5` (`Sign(0) = 0` [SG]); `z = numer/σ`; `p = 2 * min(Φ(z), 1 - Φ(z))` with `Φ(x) = Erfc(-x/√2)/2` [ND].
7. **Errors become p = 1.** Any error (empty, all equal) is reported as `P = 1` plus a warning, so it is never significant [ANONE].
8. **Minimum samples.** `uTestMinP[n]` (smallest achievable two-sided p with n per side, generated by [MKT] with maximally separated samples): 1→1, 2→0.333, 3→0.1, 4→0.0286, 5→0.00794, 6→0.00216, 7→0.000583, 8→0.000155, 9→4.11e-05. At alpha 0.05 the smallest workable n is 4 per side; when `P > Alpha` and **both** n1, n2 are below that, the warning "need >= 4 samples to detect a difference at alpha level 0.05" is added [ANONE]. No hard minimum otherwise.
9. **What alpha does.** Only the verdict: `FormatDelta` prints `~` when `P > Alpha`, else the percentage [SA]. So `P == Alpha` counts as significant, while the `-alpha` help text says "significant if p < α" [MAIN]; the code is authoritative. Alpha changes neither p nor the CI. `P` can be exactly 0 only from `assume=exact` (`Compare` returns `P: 0`) [AEXACT] [SA].
10. **Median and its CI** (`-confidence`, default 0.95, independent of alpha) [ANONE] [QCI]:
    - Centre: `Quantile(0.5)` using R8 interpolation, `h = 1/3 + q(N + 1/3)` [SMP]; at q = 0.5 this is `(N+1)/2`, i.e. the ordinary median (= `statistics.median`; inference from the formula).
    - Interval from `Binomial(n, 0.5)` order statistics. For **n <= 30**: start at mode `x = ceil((n+1)*0.5) - 1`, `accum = PMF(x)`, `[l, r) = [x, x+1)`; while `accum < confidence` and mass remains, add the left neighbour if `PMF(l-1) >= PMF(r)` (left bias) else the right; `LoOrder = l`, `HiOrder = r`. For **n > 30**: normal approximation `N(n/2, sqrt(n/4))`, `l1 = InvCDF((1-conf)/2)` (Acklam's algorithm), `r1 = 2μ - l1`, `l = floor(floor(l1-0.5)+0.5)+1`, `r = floor(ceil(r1-0.5)+0.5)+1`, then try `r-1` if it still meets the confidence with a smaller achieved confidence. Clamp `l >= 0`, `r <= n+1`.
    - Bounds: `lo = sorted[LoOrder-1]` or `-∞` if `LoOrder < 1`; `hi = sorted[HiOrder-1]` or `+∞` if `HiOrder-1 >= n`. An infinite bound adds "need >= N samples for confidence interval"; [ANONE] searches n = 2..50 for the first finite interval (by this binomial arithmetic, 6 at 0.95: inference, not run).
    - Displayed `±` is `max(hi/centre - 1, 1 - lo/centre)` as `%.0f%%`, with `∞`, `?`, `0%` cases [SA].
11. `assume=normal` uses Welch's two-sample t-test and the mean [ANORM]; `assume=exact` returns P = 0 with a warning if values vary [AEXACT]. Neither is the default.

### 2. pytest-benchmark 5.3.1
- **No significance test.** The source contains no hypothesis test; regression checking is the threshold comparison only: `PercentageRegressionCheck` = `current/compared*100 - 100 > N` (inf when the baseline is 0), `DifferenceRegressionCheck` = `current - compared > X`, fields `min|max|mean|median|stddev|iqr`, percentage integer-only by regex [UT2]. `pytest-benchmark compare` adds display, CSV, histogram, `--between COLUMNS` and `-k` filters, no test [CLI]. Confirms the absence flagged in the existing note.
- **Rounds vary by default** [FX]. Calibration finds `iterations` per round so one round lasts at least `max(min_time, timer_precision * calibration_precision)`. Then `rounds = max(ceil(max_time / calibrated_round_duration), min_rounds)`. So the number of rounds depends on measured speed and differs between base and head and between runs. With `--benchmark-precision F`, rounds stop early once `z * stddev / sqrt(n) / mean <= F` (z from `NormalDist().inv_cdf(0.5 + confidence/2)`, Welford variance), not before `min_rounds` and n >= 2, capped at the rounds above. **Only `pedantic` fixes rounds and iterations** (`rounds`, `warmup_rounds`, `iterations`; `iterations > 1` with `setup` is a `ValueError`) [FX].
- **Flags and defaults** [PL]: `--benchmark-min-time` 0.000005 s; `--benchmark-max-time` 1.0 s ("may be exceeded if test function is very slow or --benchmark-min-rounds is large"); `--benchmark-min-rounds` 5; `--benchmark-precision` none; `--benchmark-confidence` 0.99; `--benchmark-timer` `timeit.default_timer` on CPython (= `time.perf_counter` [TIMEIT]; PyPy uses `CLOCK_MONOTONIC` [TM]); `--benchmark-calibration-precision` 10; `--benchmark-warmup` `auto` (on only for PyPy), `--benchmark-warmup-iterations` 100000 (warmup also obeys max-time); `--benchmark-disable-gc` off (when on, GC is disabled only around each timed round) [FX].
- **`--benchmark-json` shape** [PL] [ST] [SE]: top level `machine_info`, `commit_info`, `benchmarks`, `datetime` (UTC ISO), `version`. Errored benchmarks are left out. Each benchmark: `group`, `name`, `fullname`, `params`, `param`, `extra_info`, `options` (`disable_gc, timer, min_rounds, max_time, min_time, precision, confidence, warmup`), optional `cprofile`, and `stats` = `min, max, mean, stddev, rounds, median, iqr, q1, q3, iqr_outliers, stddev_outliers, outliers, ld15iqr, hd15iqr, ops, total, data, iterations`.
  - `data` is **always** in `--benchmark-json` output (`include_data=True`); saved runs carry it only with `--benchmark-save-data` [SE].
  - Each `data` element is one round's time divided by `iterations` (seconds per call) [ST]. `stddev` is `statistics.stdev` (0 for one round); `median` is `statistics.median`.
  - `machine_info`: `node, processor, machine, python_compiler, python_implementation, python_implementation_version, python_version, python_build, release, system, cpu` (py-cpuinfo). `commit_info`: `id, time, author_time, dirty, project, branch`, or `id: "unknown"` outside git [PL] [UT2]. A different `machine_info` on compare only logs a warning [PL].
- **xdist:** disabled when `--dist` is not `no` or `PYTEST_XDIST_WORKER` is set (unless skipped or already disabled); the warning is emitted once, from the controller or `gw0` [SE].
- **Async: none.** The source has no `async`, `await` or coroutine handling; the runner calls the target synchronously and times the call [FX]. **Inference:** `benchmark(async_fn)` would time only coroutine-object creation and never await it. pytest-asyncio's docs (concepts and the how-to index) say nothing about benchmarking [PAC]; in strict mode (default) pytest-asyncio handles only marked tests and `@pytest_asyncio.fixture` fixtures, and leaves synchronous tests alone [PAC]. Python 3.14: `asyncio.Runner` (3.11+) runs several calls in one loop; `Runner.run()` accepts any awaitable (3.14) and "cannot be called when another asyncio event loop is running in the same thread"; `asyncio.run` likewise [RUN]. **Design, not documented:** benchmark coroutine code from a plain synchronous test with `with asyncio.Runner() as r: benchmark(lambda: r.run(coro_fn()))` (or `pedantic`), never inside an `@pytest.mark.asyncio` test, whose loop is already running. Loop start-up is then outside the timing but task wrapping (`Runner.run` wraps a coroutine in a Task [RUN]) is inside it.

### 3. pyperf `compare_to`
- Uses **Student's two-sample, two-tailed t-test** (pooled variance) with a hard-coded 95% critical value from a lookup table (`tdist95conf_level`); significant when `|t| >= critical` [PPU]. It returns a boolean and t-score, **no p-value**, no alpha option.
- `tscore` raises `ValueError` when the samples differ in size; `is_significant_benchs` catches any exception and returns **significant = True**; two single values are also "significant" (`FIXME` comments) [PPC].
- Why not chosen (this note's reasoning): parametric (assumes normality, while benchmath's source comment says "There's substantial evidence that benchmark results are non-normal" [ANONE]), no p-value to correct for multiplicity, fails open as "significant" on unequal round counts, which pytest-benchmark produces by default (§2).

### 4. Standard library pieces for a Mann-Whitney port
- `math.erfc` [MATH]; `statistics.NormalDist().cdf(x)` is `0.5 * erfc((mu - x) / (sigma * SQRT2))` in CPython [CPS], the same expression as Go's `Erfc(-x/√2)/2` [ND]. Bit-identical results between Go's `math.Erfc` and CPython's `erfc` are [unverified].
- `math.comb` (exact integer) [MATH] versus go-moremath `Choose`: exact int64 for n <= 20, `exp(lgamma)` above [CH]; `math.lgamma` exists [MATH] if bit-matching that is wanted. `math.fsum` [MATH] is available but Go sums naively, so a bit-matching port should sum in the same order with `+`.
- `statistics.NormalDist.inv_cdf` uses Wichura AS241 [CPS], not Acklam (go-moremath) [ND]; only the n > 30 median-CI path uses an inverse CDF, so it can differ in rare rounding cases [unverified].
- `statistics.median` matches the R8 median (§1.10, inference).

### 5. Action and tool versions
- `actions/setup-python` latest **v7.1.0**, published 2026-10-22, tag commit `6d4fd22b20465ccc0f7354476588e8df7c9ca0e0`.
- `astral-sh/setup-uv` latest **v10.4.0**, published 2026-11-20, tag commit `1db35dd8eee11c5894872e0b383ae6c406cf738d`. Inputs include `version` (default: from `pyproject.toml` or `latest`), `python-version` (sets `UV_PYTHON`), `enable-cache` (`auto`), `working-directory` [SUV].
- uv latest **0.13.10** (2026-11-24). pytest-benchmark 5.3.1; pyperf 2.11.0; pytest-xdist 3.8.0 (PyPI JSON).

### 6. uv environments per worktree
- `uv sync --frozen`: "Run without updating the uv.lock file"; uses the lockfile as source of truth; errors if the lockfile is missing; dependency changes in `pyproject.toml` not yet locked are not installed. `--locked` instead errors if the lockfile needs updating. Env `UV_FROZEN` / `UV_LOCKED` [UVCLI] [UVSYNC] [UVENV].
- Project environment defaults to `.venv` at the **workspace root**; `UV_PROJECT_ENVIRONMENT` (since 0.4.4) overrides it; a relative path resolves against the workspace root, an absolute path is used as-is and, shared across projects, "will be overwritten by invocations in each project" [UVCFG] [UVENV]. uv ignores `VIRTUAL_ENV` for project commands unless `--active` [UVCFG].
- **Inference:** each `git worktree` is its own directory with its own `pyproject.toml`, so the default `.venv` already gives base and head separate environments; never set an absolute `UV_PROJECT_ENVIRONMENT` for both.

## Actionable Techniques (design, not documented, unless cited)

1. Collect per-round samples from `--benchmark-json` `stats.data` (always present there [SE]); key benchmarks by `fullname`.
2. Fix the sample size: use `benchmark.pedantic(rounds=R, iterations=I, warmup_rounds=W)` [FX], or accept varying rounds, since the U-test handles n1 ≠ n2 [UT]. R of at least 10 per side matches benchstat's guidance; never fewer than 4 [ANONE].
3. Port §1 steps 1 to 9 into a small stdlib-only script; test it against benchstat's own `uTestMinP` table (exact path) and hand-computed normal-path cases; implement literally (no clamp, `P == alpha` significant, errors → p = 1) if parity with benchstat is the goal.
4. Apply Holm or Bonferroni over the benchmarks yourself (see the Go note); pytest-benchmark and benchstat have none.
5. Base and head: `git worktree add -d`, `uv sync --frozen` in each (own `.venv`), interleave runs, no xdist, `--benchmark-disable-gc` optional.
6. Coroutines: sync test plus `asyncio.Runner` (§2).
7. Pin `actions/setup-python@6d4fd22b20465ccc0f7354476588e8df7c9ca0e0 # v7.1.0` or `astral-sh/setup-uv@1db35dd8eee11c5894872e0b383ae6c406cf738d # v10.4.0`, with `version: "0.13.10"`.

## Applies To

| Skill/Agent | Gap | What the docs add |
|---|---|---|
| python-performance-test | #1500 rebuild; W3C-36 to 38 | Exact U-test algorithm to port, JSON fields, varying rounds, no async, pyperf rejection reason |
| python-makefile | uv sync, worktrees | `--frozen`, environment location |
| ci-pipeline | action pinning | Current setup-python and setup-uv SHAs |

## Candidate New Skills/Agents

None.

## Key Terminology

Mann-Whitney U Test, Exact Distribution, Normal Approximation, Tie Correction, Continuity Correction, Order Statistic, Round, Iteration, Calibration, Pedantic Mode.

## Caveats

- [unverified] Bit-identical p-values between a Python port and Go: Go `Erfc`/`Lgamma` versus CPython `erfc`/`lgamma`, and Acklam versus Wichura inverse CDF, may differ in the last bits; this matters only at the exact alpha boundary.
- [unverified] That the tie-conditional U distribution is always symmetric, so `2 * CDF(Usmall)` never exceeds 1; the source does not clamp.
- The DP equivalence for the tie case (§1.5) and the "6 samples at 0.95" median-CI minimum are this note's derivations, not run.
- [unverified] Behaviour of `benchmark(async_fn)` in practice (inferred from source); pytest-asyncio documents nothing on benchmarking.
- pyperf's reason-for-rejection is design reasoning on documented source behaviour.

## Answers to audit questions

| Question | Answer | Status |
|---|---|---|
| 1. benchstat test | Two-sided Mann-Whitney U (go-moremath f10218a); midranks for ties; exact if no ties and n <= 50 per side, or ties and n <= 25, else normal with tie and continuity correction; p = 1 when U1 = U2 or on error; `~` iff P > alpha; min 4 per side at 0.05 (warning only); median CI from binomial order statistics (exact n <= 30, normal above) [UT] [UD] [ANONE] [QCI] [SA] | Confirmed from pinned source |
| 2. pytest-benchmark | No significance test; thresholds only; JSON fields above, `data` always in `--benchmark-json`; rounds vary unless `pedantic`; precision stopping; defaults listed; disabled under xdist; no async support [PL] [FX] [ST] [SE] [UT2] | Confirmed from 5.3.1 source; async usage inferred |
| 3. pyperf `compare_to` | Student's pooled t-test, fixed 95% table, no p-value; unequal sizes or errors count as significant [PPU] [PPC] | Confirmed from 2.11.0 source |
| 4. stdlib | `math.erfc`, `math.comb`, `math.lgamma`, `statistics.NormalDist.cdf`, `statistics.median` [MATH] [STAT] [CPS] | Confirmed; bit parity unverified |
| 5. Versions | setup-python v7.1.0 `6d4fd22…`; setup-uv v10.4.0 `1db35dd…`; uv 0.13.10 | Confirmed |
| 6. uv | `--frozen` uses lock as-is; `.venv` at workspace root by default; `UV_PROJECT_ENVIRONMENT` relative or absolute [UVCLI] [UVCFG] [UVENV] | Confirmed; per-worktree default inferred |
