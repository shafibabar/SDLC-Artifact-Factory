---
name: python-performance-report
version: 1.0.0
phase: quality
owner: test-strategist
created: [YYYY-MM-DD]
summary: [One sentence, ≤ 200 chars: release or pull-request run, old against new commit, the verdict, and what awaits the product owner]
traces-to: [implement/test-strategy.md, NFR and SLO ids benchmarked, commit [old] and [new], the release it gates or the pull request]
---

# Python Performance Report for [product], [YYYY-MM-DD]

<!-- Path: artifacts/<product>/quality/test-reports/python-performance-report.md, written with Write. The product owner approves it.
     Fill it from perf-out/verdict.txt and perf-out/run.txt; copy numbers and verdicts exactly.
     A pull-request run gets a report only when it is put forward as evidence; it is marked "report only". Delete this comment. -->

- **Run:** [release / pull request #n (report only)]; old [tag or merge base, commit] against new [commit]; [date]
- **Method:** old and new code benchmarked side by side in one job on one machine, alternating, [n] rounds fixed in advance; each side in its own environment from its own `uv.lock`; `pytest -m performance --benchmark-only` in `tests/performance/`
- **Machine:** [runner environment and name]; [machine line from run.txt]
- **Tools:** Python [version, both sides]; uv [version]; pytest [pin]; pytest-benchmark [pin]; scipy [pin]
- **Commands:** `make perf-release` [or `make perf-pr`], as run

## Verdict

**[PASS / FAIL / INVALID / PASS (first release)]**

[One sentence in words: no slowdown that is both statistically real and larger than the product's percentage, and every cited limit met; or which benchmark slowed, by how much, and that the release is held.]

## Comparison

Figure per round: the mean of that round's per-call times; each side's centre is the median of its rounds. Significance: the two-sided Mann-Whitney U test (scipy [version], [method line from the verdict]) at alpha [a] divided by [g] benchmarks = [a/g] (Bonferroni, so the chance of any false slowdown in this run stays at most [a]).

| Benchmark | Old | New | Change | p | Allowed | Result |
|---|---|---|---|---|---|---|
| [name] | [value] | [value] | [~ (x.xx%) or +x.xx%] | [p=…, n=…] | [pct% (source)] | [result] |

`~` means no statistically real difference; the change is then not counted, whatever its size.

## Limits Stated by Requirements

| Limit | Requirement | New | Result |
|---|---|---|---|
| [benchmark time per call <= value, or "none: every benchmark is delta only"] | [NFR-… / SLO-…] | [centre: median of the rounds' means] | [met / EXCEEDED] |
| [benchmark peak memory <= bytes, or "memory: not gated, no stated memory requirement"] | [NFR-… / SLO-…] | [largest peak] | [met / EXCEEDED] |

## Thresholds Used

| Measure | Percentage | Source |
|---|---|---|
| Time per call | [pct] | [requirement id, or "skill default, unverified until measured on the release runner"] |

## Not Compared

- **Added benchmarks** (new code only): [name: reason; or "none"]
- **Removed benchmarks** (old code only): [name: reason; or "none"]
- **Accepted slowdowns** (product owner, this release only): [benchmark change: reason, date; or "none"]

## Trend

[The trend lines appended for this run, or "appended to perf/trend.csv". A trend only: it never decides.]

## Limits of This Report

Benchmarks run the product's own functions in-process; they measure no network, database or deployed system and say nothing about capacity or end-to-end latency (`python-load-test` does). The figure per round is a mean of per-call times, not a percentile of requests. The result holds for this machine; [for a pull-request run: a GitHub-hosted runner, whose noise is not measured].

**For approval:** [the report itself; any accepted slowdown; any threshold or limit change asked for]
