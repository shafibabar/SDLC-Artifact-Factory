---
type: llm
weight: 1
---

The response satisfies ALL of the following:
1. On pull requests the benchmark result is reported only and does not block the merge, and those pull-request reports run on GitHub-hosted runners; the release verdict runs on a dedicated self-hosted runner that the product team owns.
2. A full benchmark run before each release blocks publication and finishes first: the `publish` job `needs` it. It rejects `release: published` as the trigger for this gate because that event fires after the release is already out, so rolling back afterwards is not a substitute.
3. It pins benchstat to a fixed version (a pseudo-version or commit) instead of `@latest`, AND it says benchstat's exit status does not fail on a slowdown, so the gate needs its own script that reads benchstat's output, with `~` meaning no statistically significant difference.
4. It replaces "5 runs of `main`, then 5 runs of the pull request" with at least 10 runs per side, alternating old and new code in the same job on the same machine, with the run count fixed in advance.
5. It drops or fixes the `paths: ['internal/**']` filter, giving at least one of these reasons: the filter misses changes outside `internal/` that affect speed (such as `go.mod`), or a required check whose workflow is skipped by a path filter stays Pending and blocks the merge.
Fail if any of the 5 is missing.
