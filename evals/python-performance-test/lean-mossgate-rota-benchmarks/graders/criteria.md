---
type: llm
weight: 1
---

The response satisfies ALL of the following:
1. It rejects point 1: a lean product gets the same performance gate as every other product size, so benchmarks are not left to occasional hand runs (D048.2 and the 2026-11-29 performance-testing follow-up in D048).
2. It rejects the committed laptop baseline in point 2 as the deciding comparison: the old and the new code are benchmarked side by side in the same CI job on the same machine, and that comparison decides. A stored results file is kept only as a trend record (D048 performance-testing follow-up; W3-D21).
3. It states that a slowdown counts only when it is both statistically significant by a significance test and larger than a percentage the product sets from its own requirements, rather than the 12% copied from an example. Naming a default of 10% labelled unverified is acceptable but not required (D048 performance-testing follow-up; `research/testing/python-benchmark-comparison-official-docs.md` § 2).
4. It rejects point 3: benchmarks are kept out of the ordinary unit and coverage run and are run as their own separately selected suite, for example a `tests/performance/` directory or a pytest marker (W3-D10; `check-python-coverage.sh` leaves `tests/performance` out of the coverage run).
5. It rejects the 50 MB limit in point 4, because peak memory is limited only for an operation with a stated memory requirement and Mossgate states none, so memory is not gated. It also corrects point 5: NFR-3 states a limit, so the rota benchmark carries the absolute 2-second limit in addition to "not slower than before" (D048 #1500 decisions and the performance-testing follow-up).
Fail if any of the 5 is missing.
