# Template: Make Targets

Self-contained. Copy these lines into the product's `Makefile` (`go-makefile` owns the rest of it). They were run in this skill's lab with macOS's own `/usr/bin/make` (GNU Make 3.81) and Go 1.27.4, 2026-11-29: `perf-tools`, `perf-pr` and `perf-release` (the last with the two runner variables set by hand, since no self-hosted runner was available). Recipe lines start with a tab.

### `Makefile` (the performance lines)

```make
# go-performance-test: old against new code, side by side (decision D048).
# benchstat has no releases, only pseudo-versions: pin one, never @latest.
BENCHSTAT_VERSION := v0.0.0-20261117185222-4febdb082b2c
TOOLS := $(CURDIR)/.tools

.PHONY: perf-tools perf-pr perf-release

perf-tools: ## Install benchstat at the pinned version into .tools/
	GOBIN=$(TOOLS) go install golang.org/x/perf/cmd/benchstat@$(BENCHSTAT_VERSION)

perf-pr: ## Pull request: old (merge base) against new; report only
	bash scripts/run-go-performance.sh --mode pr $(PERF_OLD)
	bash scripts/check-go-performance.sh --mode pr --benchstat $(TOOLS)/benchstat --trend perf-out/trend.csv

perf-release: ## Release: last release tag against new; blocks publication
	bash scripts/run-go-performance.sh --mode release $(PERF_OLD)
	bash scripts/check-go-performance.sh --mode release --benchstat $(TOOLS)/benchstat --trend perf-out/trend.csv
```

`PERF_OLD` is empty in CI, so the runner picks the old code itself (the merge base, or the last release tag). To compare against a chosen commit by hand: `make perf-pr PERF_OLD="--old v1.4.0"`.

### `.gitignore` (add)

```text
perf-out/
.tools/
```

The runner refuses to start on a tree with uncommitted or untracked files, because the new code it records is the commit; both folders must be ignored.

## Why each line is there

| Line | Reason |
|---|---|
| `BENCHSTAT_VERSION` a pseudo-version | benchstat has no tagged releases and its CSV format carries no stability promise; the verdict parser was proven against this version |
| `GOBIN=$(TOOLS)` | Installs into the repository's own ignored folder, not into the user's `~/go/bin` |
| Two commands, no pipe | A pipe or `|| true` would hide the verdict's exit status; the verdict also writes `perf-out/verdict.txt` |
| `--trend perf-out/trend.csv` | Trend lines for the report and the committed `perf/trend.csv`; they never decide |
| Not in `ci:` | Ten or more rounds on two builds take minutes; the comparison is its own job |
