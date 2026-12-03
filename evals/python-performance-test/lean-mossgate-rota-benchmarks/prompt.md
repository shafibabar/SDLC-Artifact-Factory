---
max_turns: 8
timeout_seconds: 300
allowed_tools: [Read, Glob, Grep, Skill]
---

I'm the product owner for **Mossgate**, a volunteer-shift scheduler for community gardens, on the **lean** profile. The backend is Python (pytest, pytest-benchmark, uv). Our one performance requirement is NFR-3: "Building the weekly rota for 500 volunteers finishes within 2 seconds." There is no stated memory requirement. A developer proposes this plan for speed testing:

1. We are lean, so a full performance gate is overkill. Benchmarks are run by hand on a developer laptop now and then.
2. If we do add CI, we commit the laptop's `.benchmarks/` results as the baseline, and CI runs `pytest --benchmark-compare=baseline --benchmark-compare-fail=median:12%`. The 12% comes from an example we found online.
3. Benchmarks go in `tests/benchmarks/` so the normal `pytest` run, the one that also measures coverage, picks them up with everything else.
4. To be safe, every benchmark also fails if peak memory goes above 50 MB.
5. The rota benchmark only checks "not slower than last time"; we do not want a fixed time limit anywhere.

Please confirm or correct each point.

Use this plugin's python-performance-test skill. Answer in your reply, not in a file, and keep it short: one direct answer per point, with only the few lines of configuration or code needed.
