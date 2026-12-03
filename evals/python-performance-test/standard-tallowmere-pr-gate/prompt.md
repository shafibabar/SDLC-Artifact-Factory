---
max_turns: 8
timeout_seconds: 300
allowed_tools: [Read, Glob, Grep, Skill]
---

I'm the product owner for **Tallowmere**, an invoice-matching product for wholesale bakeries, on the **standard** profile, written in Python with pytest-benchmark. We benchmark three hot paths tied to our SLOs. The team already compares the base branch and the pull request in the same job. Their proposed CI changes:

1. Every pull request runs the benchmarks on `ubuntu-latest` and is blocked if any benchmark is more than 10% slower. That is our only performance check; there is no separate release run.
2. If the benchmark job itself crashes or a benchmark errors, mark the check neutral so the pull request is not held up.
3. Add `pytest-xdist` with `-n auto` to the benchmark job so it finishes faster.
4. Use `--benchmark-compare-fail=median:10%` as our statistical test, so we do not need another tool.
5. When the check flags a slowdown, rerun it with more rounds, and if that run passes, merge.

Please confirm or correct each point.

Use this plugin's python-performance-test skill. Answer in your reply, not in a file, and keep it short: one direct answer per point, with only the few lines of configuration or code needed.
