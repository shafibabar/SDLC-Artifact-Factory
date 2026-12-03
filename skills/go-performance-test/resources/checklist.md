# Go Performance Testing Checklist

Copy into the working notes and tick each line before answering or handing off. A line that cannot be ticked is either fixed or named in the answer as open.

## What is benchmarked

- [ ] Every speed-related NFR and SLO row read; the in-process functions on each path listed by id
- [ ] Functions a profile showed hot added, with the profile's date
- [ ] Nothing else benchmarked without a reason
- [ ] Each benchmark is delta only, or has a `limit` line citing the NFR or SLO id that states that number for that operation
- [ ] No number taken from an end-to-end latency and split into an in-process budget; no invented budget

## Benchmark files

- [ ] Every file with a benchmark starts `//go:build perf`
- [ ] `for b.Loop()` with setup before it; no `b.N` loop; `b.ReportMetric` only after the loop
- [ ] Named sub-benchmarks where input size or shape changes the cost
- [ ] Fixed inputs: no random seed, clock, network or database

## Setup

- [ ] `perf/settings.conf` from `../templates/settings.md`: rounds fixed in advance (10 or more), alpha, `max_increase sec/op` with its source, `release_runner`
- [ ] The percentage comes from a requirement id, or is marked `default-unverified` and named in every report as unverified
- [ ] `scripts/run-go-performance.sh` and `scripts/check-go-performance.sh` copied unchanged
- [ ] Make targets `perf-tools` (benchstat pinned to a pseudo-version), `perf-pr`, `perf-release`; none in `make ci`
- [ ] `perf-out/` and `.tools/` in `.gitignore`
- [ ] `performance.yml`: runs on every pull request (no `paths:`), `workflow_call` for releases, no `release:` trigger, no `continue-on-error` or `|| true`, actions pinned by full commit SHA
- [ ] Pull-request job on a GitHub-hosted runner; release job on `[self-hosted, <release_runner>]`
- [ ] The publishing workflow calls it as a job and its publish job `needs` it
- [ ] The release runner is dedicated: nothing else routed to it, same machine each time, steady CPU settings where the OS allows; the public-repository risk put to the product owner where it applies

## Each run

- [ ] From a clean, committed tree; `run.txt` says `status=complete`
- [ ] The verdict from `check-go-performance.sh`, never a percentage read off one run, a laptop, or a stored file
- [ ] Rounds not raised after seeing a result
- [ ] A renamed, added or removed benchmark declared with a reason, never left to make the run INVALID or dropped quietly
- [ ] A FAIL on a release: fixed, or an `accept` line only after the product owner's decision, with the reason
- [ ] INVALID treated as no result, never as a pass

## Report and answer

- [ ] Report from `../templates/performance-report.md` under `artifacts/<product>/quality/test-reports/`, frontmatter complete, for the product owner's approval
- [ ] It names the machine, the rounds, the correction, each threshold's source, every limit's requirement, anything not compared or accepted
- [ ] Trend lines appended to `perf/trend.csv` (trend only)
- [ ] `validate-go-performance-setup.sh` run until 0 FAIL; each WARN judged
- [ ] The answer says what was run and calls anything not run unverified
