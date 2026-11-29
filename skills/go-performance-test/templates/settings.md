# Template: the Settings File

Self-contained. Copy to `perf/settings.conf` in the product (the module root) and fill from the product's requirements. Both scripts read it; `validate-go-performance-setup.sh` checks it. The file below is the lab's (`examples/01-lean-dye-lot-matcher.md`); replace the benchmark names, the limit and the runner name.

### `perf/settings.conf`

```text
# go-performance-test settings. A line starting with # is a comment.
# What runs: go test -run '^$' -bench <bench> -benchmem -count 1 -tags perf <packages>
bench          .
packages       ./...
# Rounds: fixed before any run, at least 10. Never raised after seeing a result.
rounds         10
# Significance before the Bonferroni correction (the verdict divides it by the number of comparisons).
alpha          0.05
# The product team's dedicated self-hosted runner (its RUNNER_NAME); the release verdict runs only there.
release_runner perf-runner-01
release_tags   v*
# How much worse a statistically real change may be: max_increase <metric> <percent> <source>.
# Source: the NFR or SLO id the percentage comes from, or default-unverified (the skill's default,
# measured on one Mac, not on the product's runner). sec/op is required; B/op and allocs/op are optional.
max_increase   sec/op     10  default-unverified
max_increase   allocs/op  0   default-unverified
# Absolute limits, only where a requirement states the number for this operation:
# limit <benchmark> <metric> <value in seconds, bytes or allocations> <NFR or SLO id>
limit          Nearest    sec/op  0.00005  NFR-PERF-01
# Benchmarks on one side only (renamed, added, removed): listed, not compared.
# added   <benchmark> | <reason>
# removed <benchmark> | <reason>
# A slowdown the product owner accepted for one release, against that old release's commit only:
# accept <benchmark> <metric> <max percent> <old commit> <YYYY-MM-DD> | <reason>
```

## Filling it

| Key | From |
|---|---|
| `bench`, `packages` | `.` and `./...` select every benchmark in the module's `perf`-tagged files; narrow only when a module holds benchmarks this gate must not judge |
| `rounds` | 10 unless the release runner's measured noise needs more; decided once, recorded in the test strategy |
| `max_increase sec/op` | An NFR or SLO that states how much slowdown is acceptable, by id. With none, the skill's default **10%** labelled `default-unverified`: on the lab Mac (Apple M5, Go 1.27.4), six runs of unchanged code against itself moved a benchmark's median by at most 1.49% (mean 0.63%, 18 comparisons, none significant), while single results within a run spread by up to 12%; 10% is about six times the largest median shift, leaving room for a noisier machine. It is unverified on any GitHub-hosted or self-hosted runner and on Linux; replace it once the product's own release runner is measured (five unchanged-against-unchanged runs) |
| `max_increase allocs/op` | `0`: allocation counts are exact, so any real increase counts. A product may allow more, by requirement |
| `max_increase B/op` | Optional; leave out unless a requirement speaks of memory per operation |
| `limit` | Only an NFR or SLO that states an in-process number for this operation; never a share of an end-to-end latency |
| `release_runner` | The runner's registered name, which GitHub exposes as `RUNNER_NAME` |
| `accept` | Written only after the product owner accepts a deliberate slowdown, with their reason and date |

The product's config may hold the same percentage as `methodology_parameters.perf_regression_threshold_pct` in `sdlc-config.json` (`sdlc-config-management`); the scripts read only this file, so keep the two equal.
