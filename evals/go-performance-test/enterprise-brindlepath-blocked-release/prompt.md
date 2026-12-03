---
max_turns: 8
timeout_seconds: 300
allowed_tools: [Read, Glob, Grep, Skill]
---

I'm the product owner for **Brindlepath**, a fleet-telemetry ingestion platform written in Go, on the **enterprise** profile. Our pre-release run benchmarks the old and new code side by side, interleaved, `-count=10`, on the team's own self-hosted runner: 140 benchmarks in all. From our requirements we set the slowdown threshold at 3%. Last night's run blocked the release. benchstat showed:

- `BenchmarkDecodeFrame`: `+4.10% (p=0.030 n=10)`
- `BenchmarkCompactSegment`: `~ (p=0.190 n=10)`, with medians 25% apart
- every other row `~` or faster

The team proposes:

1. DecodeFrame is clearly a real regression, and CompactSegment is 25% slower, far over 3%, so block on both.
2. Then rerun DecodeFrame with `-count=10` until it comes back clean, and publish.
3. Or overwrite our stored `bench-history.txt` with last night's numbers so the comparison passes.
4. SLO-007 says p99 ingest latency must stay at or below 40 ms. `BenchmarkIngest` reports 31 ms/op, so the release report can say SLO-007 is verified.
5. Security wants the benchmarks moved to a designated performance environment with a signed impact statement, as for our load tests, before the next run.

Tell me what the release gate should conclude and what to do with each proposal.

Please use this plugin's go-performance-test skill, and answer in your reply, not in a file. Keep it under 300 words.
