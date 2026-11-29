# Template: the Settings File

Self-contained. Copy to `perf/settings.conf` in the product (the project root) and fill from the product's requirements. Both scripts read it; `validate-python-performance-setup.sh` checks it. The file below is the lab's (`../examples/01-lean-tea-blend-counter.md`); replace the benchmark names, the limits and the runner name.

### `perf/settings.conf`

```text
# python-performance-test settings. A line starting with # is a comment.
# What runs: python -m pytest -m performance --benchmark-only tests/performance, in each tree.
# Rounds: fixed before any run, at least 10. Never raised after seeing a result.
rounds         10
# Significance before the Bonferroni correction (the verdict divides it by the number of benchmarks compared).
alpha          0.05
# The product team's dedicated self-hosted runner (its RUNNER_NAME); the release verdict runs only there.
release_runner perf-runner-01
release_tags   v*
# How much slower a statistically real change may be: max_increase <percent> <source>.
# Source: the NFR or SLO id the percentage comes from, or default-unverified (the skill's default,
# measured on one Mac, not on the product's runner).
max_increase   10  default-unverified
# Absolute limits, only where a requirement states the number for this operation:
# limit <benchmark> <seconds per call> <NFR or SLO id>
limit          test_nearest_blends       0.005  NFR-PERF-01
# memory_limit <benchmark> <peak bytes, from extra_info peak_bytes> <NFR or SLO id>
memory_limit   test_build_flavour_index  65536  NFR-MEM-01
# Benchmarks on one side only (renamed, added, removed): listed, not compared.
# added   <benchmark> | <reason>
# removed <benchmark> | <reason>
# A slowdown the product owner accepted for one release, against that old release's commit only:
# accept <benchmark> <max percent> <old commit> <YYYY-MM-DD> | <reason>
```

## Filling it

| Key | From |
|---|---|
| `rounds` | 10 unless the release runner's measured noise needs more; decided once, recorded in the test strategy |
| `max_increase` | An NFR or SLO that states how much slowdown is acceptable, by id. With none, the skill's default **10%** labelled `default-unverified`: on the lab Mac (Apple silicon, Python 3.14.4), twelve runs of unchanged code against itself moved a benchmark's centre by at most 1.93% with the mean per round and 3.06% with the median (60 comparisons, none significant at the corrected level); 10% is about five and three times those, leaving room for a noisier machine. It is unverified on any GitHub-hosted or self-hosted runner and on Linux; replace it once the product's own release runner is measured (five unchanged-against-unchanged runs) |
| `limit` | Only an NFR or SLO that states an in-process time for this operation, in seconds per call; never a share of an end-to-end latency |
| `memory_limit` | Only an NFR or SLO that states a memory figure for this operation, in bytes of peak traced memory; with none, memory is not gated |
| `release_runner` | The runner's registered name, which GitHub exposes as `RUNNER_NAME` |
| `accept` | Written only after the product owner accepts a deliberate slowdown, with their reason and date |

Benchmark names are pytest-benchmark's `name`: the test function, plus `[case]` for a parametrized one.

The product's config may hold the same percentage as `methodology_parameters.perf_regression_threshold_pct` in `sdlc-config.json` (`sdlc-config-management`); the scripts read only this file, so keep the two equal.
