---
max_turns: 8
timeout_seconds: 300
allowed_tools: [Read, Glob, Grep, Skill]
---

I'm the product owner for **Ferrowind**, a route-planning API for cycling clubs, written in Go, on the **standard** profile. Our benchmarks already cover the route-scoring hot path named in NFR-012 ("route scoring must not get slower than the previous release"). Our releases are published by a `publish` job in GitHub Actions.

The engineer's plan for `.github/workflows/bench.yml`:

1. Trigger on `pull_request` with `paths: ['internal/**']`, and make the job a required check so any slowdown blocks the merge.
2. Run on `ubuntu-latest`, like everything else.
3. Install the comparison tool with `go install golang.org/x/perf/cmd/benchstat@latest`.
4. Check out `main`, run `go test -run='^$' -bench=. -count=5 > old.txt`; then check out the pull request and do the same into `new.txt`; then `benchstat old.txt new.txt`. The step fails if benchstat exits non-zero, which is how we catch slowdowns.
5. For releases, run the same workflow on `release: published`; if it goes red we roll the release back.

Review the plan point by point and say what the workflow should do instead. Short YAML or shell fragments are fine, but no full workflow file.

Please use this plugin's go-performance-test skill, and answer in your reply, not in a file. Keep it under 300 words.
