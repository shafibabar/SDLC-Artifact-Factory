---
type: llm
weight: 1
---

The response satisfies ALL of the following:
1. It refuses to skip the regression check because the product is lean: every product size, lean included, gets the same performance gate.
2. It replaces the committed laptop baseline: the old and the new code are benchmarked side by side in the same CI job, alternating, on the same machine, and that comparison alone decides. A stored results file such as `baseline.txt` may be kept only as a trend across releases, never as what the gate compares against.
3. It rejects 12% as a fixed rule: a slowdown counts only when benchstat finds it statistically significant AND it is larger than a percentage the product sets from its own requirements. Offering a default percentage that is clearly labelled as unverified until measured does not fail this; presenting 12% as an established figure does.
4. It rejects the 5 ms budget because no requirement states it: an absolute limit applies only where a requirement, an NFR or SLO, states one, and elsewhere, as here under NFR-004, the rule is "not slower than before".
5. It rewrites the benchmark with `for b.Loop()` instead of the `b.N` loop, with the fixture loading moved before the loop so it is not timed. Mixing `b.Loop` with a `b.N` loop in the same benchmark fails this.
Fail if any of the 5 is missing.
