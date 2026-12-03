# The Comparison and the Verdict

Self-contained. Read before judging a run, changing a threshold, reading pytest-benchmark's JSON by hand, or answering "is this slowdown real?". The method is the one `go-performance-test` owns (D048); this file says how Python carries it out.

## The method (decision D048, 2026-11-29)

1. **Side by side.** `run-python-performance.sh` checks the old code out in a throwaway detached worktree (`git worktree add -d`), builds each tree its own environment from its own lock file (`uv sync --frozen`, into that tree's `.venv`), and benchmarks the old and the new code in the same job, on the same machine, alternating: old then new in odd rounds, new then old in even ones. That comparison alone decides. A file of earlier results (the trend, or pytest-benchmark's `.benchmarks/` store) never decides: a number measured on another day or another machine differs for reasons that have nothing to do with the code (W3-D21).
2. **A fixed number of rounds**, at least 10 (benchstat's documentation: at least 10, 20 if possible), set in `perf/settings.conf` before any run. Rerunning until a change appears, or until it disappears, is the multiple-testing error benchstat's documentation names; "re-run at higher rounds to confirm" is that error.
3. **One figure per round.** Each round is one `pytest -m performance --benchmark-only` run per side, writing `--benchmark-json`. Its `stats.data` holds the time per call of each of the benchmark's own rounds; the figure for the round is their **mean**, as Go's ns/op is a mean per iteration. Each side then has one figure per round, like benchstat's one ns/op per `-count`.
4. **The test.** Old and new figures are compared with the **two-sided Mann-Whitney U test**, as benchstat does, computed by **scipy** (`scipy.stats.mannwhitneyu`, product owner 2026-11-29), pinned in the dev group.
5. **The verdict** (`check-python-performance.sh`) counts a slowdown only when it is **both** statistically real (p at or below the corrected level below) **and** larger than the product's percentage (`max_increase`). Each side's centre is the median of its rounds' figures, as benchstat's; the change is the new centre against the old. A big change that is not significant is noise, whatever its size; a small, real change within the percentage is reported and passes.

## Why the mean per round (the product owner's choice, with the lab evidence)

Twelve runs of unchanged code against itself on the lab Mac (5 benchmarks, 10 rounds a side, 120 samples of 10 figures):

| Figure per round | Round-to-round spread (coefficient of variation), median over samples | Lower in | Largest change of the centre | Mean change | Significant at 0.05 / at 0.01 |
|---|---|---|---|---|---|
| Median of the round's per-call times | **1.15%** | 71 of 120 | 3.06% | 0.54% | 2 / 0 of 60 |
| Mean of the round's per-call times | 2.04% | 49 of 120 | 1.93% | 0.48% | 2 / 0 of 60 |

The product owner chose the **mean** on 2026-11-29, for consistency with `go-performance-test` (Go's ns/op is a mean per iteration), although the median's rounds varied less (1.15% against 2.04%): one interrupted round moves a mean, not a median. The mean's centre moved slightly less across runs (largest 1.93% against 3.06%), both stayed far under 10%, and neither produced a false slowdown after the Bonferroni correction. This is one Mac; the product's release runner may differ.

## How scipy is called, and how close it is to benchstat

benchstat (benchmath, `assume=nothing`) computes the exact distribution when there are no ties and at most 50 values a side, the exact distribution conditional on the ties when there are ties and at most 25 a side, and otherwise the normal approximation with tie and continuity correction; it reports p = 1 when every value is equal, and prints `~` only when p > alpha (`research/testing/python-benchmark-comparison-official-docs.md`). The verdict calls scipy to match:

| Samples | scipy call | Matches benchstat |
|---|---|---|
| No ties, at most 50 a side | `method="exact"` | Yes |
| Ties, at most 25 a side, at most 200,000 arrangements (about 10 a side) | `method=PermutationMethod(n_resamples=np.inf)`: every arrangement, conditional on the ties | Yes |
| Ties beyond that, or more than 50 a side | `method="asymptotic"`, `use_continuity=True` (tie corrected) | Differs only for ties at 11 to 25 a side, where benchstat counts exactly |
| Every value equal | no call; p = 1 | Yes |

Significant means p **at or below** the corrected alpha, as benchstat's code does.

**Checked in the lab:** the same 94 pairs of samples were given to benchstat (pinned `v0.0.0-20261117185222-4febdb082b2c`, built with Go 1.27.4) and to scipy 1.18.1. 89 printed the same p to benchstat's three decimals: all 75 pairs from real runs (no ties), and every synthetic pair without ties (10, 40 and 60 a side), with ties at 5, 10 and 30 a side, or all equal. The five that differed were all tied samples at 20 and 25 a side, where benchstat counts exactly and scipy approximates: by at most 0.003 (0.821 against benchstat's 0.819, 0.883 against 0.880). Timing figures are floats and had no ties in any real run.

## The percentage

The product sets it from its own requirements: an NFR that says "no release may slow recipe parsing by more than 5%" gives `max_increase 5 NFR-PERF-03`. Without one, the skill's default **10%** applies, labelled `default-unverified` in the settings and in every report until the product has measured its own release runner's noise (run unchanged code against itself five times and look at the spread of the changes; `../examples/01-lean-tea-blend-counter.md` shows how).

## Many benchmarks at once: the correction

At 0.05, about 5% of unchanged benchmarks will look significantly changed by chance; neither benchstat nor pytest-benchmark corrects for that. The verdict applies the **Bonferroni** correction (NIST/SEMATECH e-Handbook, 7.4.7.3): with g benchmarks compared, each is tested at alpha / g, so the chance of any false slowdown in the whole run stays at most alpha (D048, 2026-11-29). In the lab, unchanged code compared with itself fell under an uncorrected 0.05 in 2 of 60 comparisons (lowest p = 0.015), each a false slowdown or speed-up; at 0.05 / 5 = 0.01 none did.

## Absolute limits

Only where a requirement states one: `limit <benchmark> <seconds per call> <NFR-or-SLO-id>` and `memory_limit <benchmark> <bytes> <id>`. The time limit is compared with the new code's centre (the median of its rounds' means), the memory limit with the largest `peak_bytes` over the new rounds. The verdict refuses a limit line without an id, and a memory limit on a benchmark that records no `peak_bytes`. Everywhere else the rule is "not slower than before", and memory is not gated. In the lab, a +29% slowdown (391 µs to 506 µs) still met its 5 ms limit: the comparison, not the limit, caught it.

## Verdicts

| Verdict | Meaning | Release mode | Pull-request mode |
|---|---|---|---|
| PASS | No real slowdown over the percentage; every cited limit met | exit 0 | exit 0 |
| FAIL | A real slowdown over the percentage, or a limit exceeded | exit 1: no release | exit 0: report only |
| INVALID | Nothing was judged (below) | exit 2 | exit 2 |

INVALID: `run.txt` missing or not `status=complete`; made in the other mode; not exactly the fixed number of JSON files a side; a file empty, unreadable or measured on another commit (pytest-benchmark's `commit_info.id`); a benchmark missing from a round; two benchmarks with one name; rounds or iterations that differ between runs (a benchmark without `pedantic`); two Python versions; a benchmark on one side only and not declared; a release run not on the named self-hosted runner; a limit or threshold without a requirement source; scipy not importable in the project's environment.

## Benchmarks that exist on one side only

A benchmark renamed, added or removed cannot be compared. Declare it: `added <name> | <reason>` or `removed <name> | <reason>`; it is then listed as "not compared" and left out of the correction's count. Undeclared, the run is INVALID, so a benchmark that silently stopped running cannot pass for one that did not slow down.

## Accepted slowdowns

`accept <benchmark> <max-pct> <old-commit> <YYYY-MM-DD> | <reason>`: the product owner accepts a deliberate slowdown for one release. It applies only in release mode, only against that old commit, and only up to that percentage; the next release compares with the slower code as normal. It is listed in the report.

## Reading pytest-benchmark's JSON (5.3.1, as seen in the lab)

- Top level: `machine_info`, `commit_info`, `benchmarks`, `datetime`, `version`. `commit_info.id` is the commit of the tree pytest ran in, which is how the verdict proves the old run measured the old code.
- Each benchmark: `name` (`test_parse_recipe`, `test_rank[3000]`), `fullname`, `extra_info` (where `peak_bytes` goes), `options`, and `stats`: `min`, `max`, `mean`, `stddev`, `rounds`, `median`, `iqr`, `ops`, `iterations`, and `data`, one time per call for each of its rounds (round time divided by `iterations`). `data` is always in `--benchmark-json` output.
- A benchmark that errored is left out of the file; the verdict then finds it missing from that round.
- pytest-benchmark has no significance test; `--benchmark-compare-fail` is a plain percentage against a stored run, and is never this skill's gate.

## The trend

`--trend <file>` appends one CSV line per compared benchmark (date, mode, commits, Python, runner, benchmark, old and new centres, change, p, how p was computed, result). Release runs' lines go into `perf/trend.csv` with the report. It shows drift across releases; it never decides a verdict.
