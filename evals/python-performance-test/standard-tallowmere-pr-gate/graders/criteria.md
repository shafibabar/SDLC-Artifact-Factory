---
type: llm
weight: 1
---

The response satisfies ALL of the following:
1. It rejects blocking pull requests on a slowdown: on a pull request a real slowdown is only reported. It also states that the blocking verdict is a full run before each release on a dedicated self-hosted runner the product team owns, not on `ubuntu-latest` (D048 performance-testing follow-up, 2026-11-29).
2. It rejects point 2: a broken run (a crash or an errored benchmark) is INVALID and fails the job even on a pull request; only a real slowdown is report-only there (D048 #1499 rebuild details, "Broken runs").
3. It rejects `pytest-xdist` in the benchmark job, because pytest-benchmark disables itself under xdist, so the benchmarks would not be measured (`research/testing/python-benchmark-comparison-official-docs.md` § 2; `research/testing/pytest-benchmark-official-docs.md`).
4. It rejects point 4: `--benchmark-compare-fail` is only a percentage threshold and pytest-benchmark has no significance test. It states that significance comes from the two-sided Mann-Whitney U test computed with scipy (research note § 2; D048 #1500 decisions).
5. It rejects point 5: rerunning until a run passes is multiple testing, which makes a chance result count; the number of runs or rounds is fixed in advance and the first verdict stands (`research/testing/go-benchmark-comparison-official-docs.md` § 3; `research/testing/benchstat-official-docs.md`).
Fail if any of the 5 is missing.
