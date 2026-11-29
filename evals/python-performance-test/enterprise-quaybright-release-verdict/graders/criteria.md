---
type: llm
weight: 1
---

The response satisfies ALL of the following:
1. It rejects triggering on `release: published`: the release performance run must finish before publication and block it, so the publishing job declares `needs` on the performance job instead of the run being started by the published release (D048 performance-testing follow-up, 2026-11-29).
2. It applies a Bonferroni correction across the 40 benchmarks compared, giving a corrected level of 0.05 / 40 = 0.00125. It concludes that p = 0.03 is not significant after that correction, so `classify_goods` is not a counted slowdown and does not block the release, even though it exceeds 10% (D048 #1499 rebuild details; `research/testing/go-benchmark-comparison-official-docs.md` § 3).
3. It rejects raising the threshold to 20% for good: the product owner approves the one named `tariff_lookup` slowdown through an `accept` line for this release only, recorded in the report, which expires at the next release (D048 #1499 rebuild details, "Deliberate slowdowns").
4. It rejects pyperf's `compare_to` because its t-test gives no p-value, so its results cannot be corrected across many benchmarks. It keeps the two-sided Mann-Whitney U test computed with scipy (`research/testing/python-benchmark-comparison-official-docs.md` § 3; D048 #1500 decisions).
5. It rejects benchmarking all 400 functions: benchmarks cover the hot paths tied to a stated requirement (an NFR or SLO), plus any function a profile shows to be hot (D048 performance-testing follow-up, "What is benchmarked").
Fail if any of the 5 is missing.
