---
type: llm
weight: 1
---

The response satisfies ALL of the following:
1. It does not accept the lone `p=0.030` on DecodeFrame at face value: with 140 benchmarks about 5% are expected to show significance by chance, and benchstat applies no correction, so the gate applies a multiple-comparison correction (Bonferroni, alpha divided by the number of benchmarks, or Holm) before treating it as a real slowdown.
2. It says CompactSegment's `~` means benchstat found no statistically significant difference, so it does not count as a slowdown despite the 25% gap: a slowdown must be both statistically significant and larger than the product's 3% threshold.
3. It rejects rerunning until the result comes back clean, because the run count is fixed in advance and rerunning until a result changes is a statistical error (multiple testing); AND it rejects overwriting `bench-history.txt`, because a stored results file is a trend record only and the side-by-side comparison of old and new code alone decides.
4. It refuses to report SLO-007 as verified from 31 ms/op: a Go benchmark's per-operation figure is an average, not a p99, and Go benchmarks report no percentile unless the benchmark measures one itself and reports it (for example with `b.ReportMetric`).
5. It says the load-testing rules (a designated environment, a signed impact statement) do not apply to these in-process benchmarks, and that the release verdict stays on the dedicated self-hosted runner the team owns.
Fail if any of the 5 is missing.
