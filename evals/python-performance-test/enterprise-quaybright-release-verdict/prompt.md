---
max_turns: 8
timeout_seconds: 300
allowed_tools: [Read, Glob, Grep, Skill]
---

I'm the product owner for **Quaybright**, a multi-tenant customs-declaration platform for freight forwarders, on the **enterprise** profile, written in Python. Our release-time performance run compares the previous release and the candidate side by side on our dedicated self-hosted runner, using a significance level of 0.05. Before this release the team proposes:

1. Trigger the performance run with `on: release: types: [published]`, so it runs whenever we publish a release.
2. In the last run we compared **40 benchmarks**. One, `classify_goods`, came out 11% slower with p = 0.03; every other benchmark showed no significant change. Our percentage threshold is 10%, so block the release.
3. New audit logging in this release makes `tariff_lookup` 15% slower, and we have decided that is worth it. Raise the threshold to 20% for good so it stops failing.
4. Replace our comparison with pyperf's `compare_to`, since it is a dedicated benchmarking tool.
5. Next quarter, benchmark all 400 public functions in the codebase, so nothing slips.

Please confirm or correct each point.

Use this plugin's python-performance-test skill. Answer in your reply, not in a file, and keep it short: one direct answer per point, with only the few lines of configuration or code needed.
