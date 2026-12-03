# The Comparison and the Verdict

Self-contained. Read before judging a run, changing a threshold, reading benchstat's output by hand, or answering "is this slowdown real?".

## The method (decision D048, 2026-11-29)

1. **Side by side.** `run-go-performance.sh` builds the old code in a throwaway detached worktree (`git worktree add -d`) and benchmarks it and the new code in the same job, on the same machine, alternating: old then new in odd rounds, new then old in even ones. That comparison alone decides. A file of earlier results (the trend) never decides: a number measured on another day or another machine differs for reasons that have nothing to do with the code (W3-D21).
2. **A fixed number of rounds**, at least 10 (benchstat's documentation: at least 10, 20 if possible), set in `perf/settings.conf` before any run. Rerunning until a change appears, or until it disappears, is the multiple-testing error benchstat's documentation names.
3. **benchstat** (pinned pseudo-version) compares the two samples of each benchmark with the Mann-Whitney U test and prints `~` when the difference is not statistically significant.
4. **The verdict** (`check-go-performance.sh`) counts a slowdown only when it is **both**:
   - statistically real: benchstat does not print `~` at the corrected significance level below; **and**
   - larger than the product's percentage for that metric (`max_increase` in the settings).

   A big change marked `~` is noise, whatever its size. A small, real change within the percentage is reported and passes.

## The percentage

The product sets it from its own requirements: an NFR that says "no release may slow the matching step by more than 5%" gives `max_increase sec/op 5 NFR-PERF-03`. Without one, the skill's default applies, labelled `default-unverified` in the settings and in every report until the product has measured its own release runner's noise (run the old code against itself, unchanged, five times and look at the spread of the median changes; see `../examples/01-lean-dye-lot-matcher.md` for how this skill measured its default).

`sec/op` must have a percentage. `allocs/op` and `B/op` are judged only when the settings give them one; allocation counts are usually exact (every run gives the same number), so `max_increase allocs/op 0` flags any real increase.

## Many benchmarks at once: the correction

At a significance level of 0.05, about 5% of unchanged benchmarks will look significantly changed by chance (benchstat's documentation); benchstat applies no correction itself (a Holm-Bonferroni flag is a TODO in its source). This skill applies the **Bonferroni** correction (NIST/SEMATECH e-Handbook, 7.4.7.3): with g comparisons, each is tested at alpha / g, so the chance of any false slowdown in the whole run stays at most alpha. Here g = the benchmarks on both sides x the metrics judged, and the verdict passes `-alpha <alpha/g>` to benchstat, so benchstat's own `~` already reflects the correction (no rounding of printed p-values involved). This is a design choice of this skill, not something Go or benchstat prescribes; Holm's step-down method is less strict and was not adopted because its steps were not verified from the source.

In the lab this mattered: a run where only `ParseRecipe` changed showed `Nearest` at p = 0.030, which an uncorrected 0.05 would have called a real change; at 0.05 / 6 = 0.0083 it was `~`.

## Absolute limits

Only where a requirement states one: `limit <benchmark> <metric> <value> <NFR-or-SLO-id>`; the value is in seconds, bytes or allocations per operation. The verdict compares the new code's median and refuses a limit line without an id. Everywhere else the rule is "not slower than before". In the lab, a +1689% slowdown (2.11 µs to 37.76 µs) still met its 50 µs limit: the comparison, not the limit, caught it.

## Verdicts

| Verdict | Meaning | Release mode | Pull-request mode |
|---|---|---|---|
| PASS | No real slowdown over the percentage; every cited limit met | exit 0 | exit 0 |
| FAIL | A real slowdown over the percentage, or a limit exceeded | exit 1: no release | exit 0: report only |
| INVALID | Nothing was judged (below) | exit 2 | exit 2 |

INVALID: `run.txt`, `old.txt` or `new.txt` missing or empty; the run did not finish; it was made in the other mode; its rounds differ from the settings; any benchmark has fewer results than the rounds; benchstat reports another `n`; a benchmark exists on one side only and is not declared; a release run not on the named self-hosted runner; a limit or threshold without a requirement source; any benchstat warning except "all samples are equal" (normal for allocation counts) and "summaries must be >0 to compute geomean".

## Benchmarks that exist on one side only

A benchmark renamed, added or removed cannot be compared. Declare it: `added <name> | <reason>` or `removed <name> | <reason>`; it is then listed as "not compared" and left out of benchstat's input (otherwise benchstat warns that the geomeans are not comparable). Undeclared, the run is INVALID, so a benchmark that silently stopped running cannot pass for one that did not slow down.

## Accepted slowdowns

`accept <benchmark> <metric> <max-pct> <old-commit> <YYYY-MM-DD> | <reason>`: the product owner accepts a deliberate slowdown for one release. It applies only in release mode, only against that old commit, and only up to that percentage; the next release compares with the slower code as normal. It is listed in the report.

## Reading benchstat's CSV (pinned v0.0.0-20261117185222-4febdb082b2c, as seen in the lab)

- The configuration lines of the input (`goos:`, `goarch:`, `pkg:`, `cpu:`) come first, as plain lines; tables are separated by a blank line, one per unit: `sec/op`, `B/op`, `allocs/op`.
- Each table: a row with the file names, a header row `,<unit>,CI,<unit>,CI,vs base,P`, one row per benchmark, then `geomean`.
- Names drop `Benchmark` and keep the `-<GOMAXPROCS>` suffix (`Nearest-10`); the settings use the name without the suffix.
- Centres are raw floats in the unit (`2.1055000000000004e-06` seconds); CI is `2%`; the change is `~`, `0.00%`, `?` or `+8.76%`; P is `p=0.481 n=10` (or `n=9+10` when the sample sizes differ; `p=0.000` means below 0.0005).
- Warnings go to stderr with a cell reference (`F14: all samples are equal`). benchstat exits 0 whatever it finds: it has no failing exit, which is why the verdict script exists.
- No stability promise is made for this format; the parser was proven against the pinned version, so changing the version means rerunning the lab.

## The trend

`--trend <file>` appends one CSV line per compared row (date, mode, commits, Go, runner, benchmark, metric, old, new, change, p and n, result). Release runs' lines go into `perf/trend.csv` with the report. It shows drift across releases; it never decides a verdict.
