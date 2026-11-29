---
name: go-performance-report
version: 1.0.0
phase: quality
owner: test-strategist
created: [YYYY-MM-DD]
summary: [One sentence, ≤ 200 chars: release or pull-request run, old against new commit, the verdict, and what awaits the product owner]
traces-to: [implement/test-strategy.md, NFR and SLO ids benchmarked, commit [old] and [new], the release it gates or the pull request]
---

# Go Performance Report for [product], [YYYY-MM-DD]

<!-- Path: artifacts/<product>/quality/test-reports/go-performance-report.md, written with Write. The product owner approves it.
     Fill it from perf-out/verdict.txt and perf-out/run.txt; copy numbers and verdicts exactly.
     A pull-request run gets a report only when it is put forward as evidence; it is marked "report only". Delete this comment. -->

- **Run:** [release / pull request #n (report only)]; old [tag or merge base, commit] against new [commit]; [date]
- **Method:** old and new code benchmarked side by side in one job on one machine, alternating, [n] rounds fixed in advance; `-benchmem`, build tag `perf`, selection `[bench]` in `[packages]`
- **Machine:** [runner environment and name]; [machine line from run.txt]
- **Tools:** Go [version, both sides]; benchstat [pseudo-version, pinned]
- **Commands:** `make perf-release` [or `make perf-pr`], as run

## Verdict

**[PASS / FAIL / INVALID / PASS (first release)]**

[One sentence in words: no slowdown that is both statistically real and larger than the product's percentage, and every cited limit met; or which benchmark slowed, by how much, and that the release is held.]

## Comparison

Significance: benchstat's Mann-Whitney test at alpha [a] divided by [g] comparisons = [a/g] (Bonferroni, so the chance of any false slowdown in this run stays at most [a]).

| Benchmark | Metric | Old | New | Change | p, n | Allowed | Result |
|---|---|---|---|---|---|---|---|
| [name] | [sec/op] | [value] | [value] | [~ or +x.xx%] | [p=…, n=…] | [pct% (source)] | [result] |

`~` means benchstat found no statistically real difference; the change is then not counted, whatever its size.

## Limits Stated by Requirements

| Limit | Requirement | New median | Result |
|---|---|---|---|
| [benchmark metric <= value, or "none: every benchmark is delta only"] | [NFR-… / SLO-…] | [value] | [met / EXCEEDED] |

## Thresholds Used

| Metric | Percentage | Source |
|---|---|---|
| sec/op | [pct] | [requirement id, or "skill default, unverified until measured on the release runner"] |
| allocs/op | [pct, or "not judged"] | [source] |
| B/op | [pct, or "not judged"] | [source] |

## Not Compared

- **Added benchmarks** (new code only): [name: reason; or "none"]
- **Removed benchmarks** (old code only): [name: reason; or "none"]
- **Accepted slowdowns** (product owner, this release only): [benchmark metric change: reason, date; or "none"]

## Trend

[The trend lines appended for this run, or "appended to perf/trend.csv". A trend only: it never decides.]

## Limits of This Report

Benchmarks run the product's own functions in-process; they measure no network, database or deployed system and say nothing about capacity or end-to-end latency (`go-load-test` does). A benchmark's time is a mean per iteration, not a percentile. The result holds for this machine; [for a pull-request run: a GitHub-hosted runner, whose noise is not measured].

**For approval:** [the report itself; any accepted slowdown; any threshold or limit change asked for]
