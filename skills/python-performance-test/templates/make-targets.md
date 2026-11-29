# Template: Make Targets

Self-contained. Copy these lines into the product's `Makefile` (`python-makefile` owns the rest of it). They were run in this skill's lab with macOS's own `/usr/bin/make` (GNU Make 3.81), uv 0.13.9 and Python 3.14.4, 2026-11-29: `perf-pr`, and `perf-release` with the two runner variables set by hand, since no self-hosted runner was available. Recipe lines start with a tab.

### `Makefile` (the performance lines)

```make
# python-performance-test: old against new code, side by side (decision D048).
# Each side gets its own environment from its own uv.lock; scipy (pinned in the
# dev group) computes the significance test.
.PHONY: perf-pr perf-release

perf-pr: ## Pull request: old (merge base) against new; report only
	bash scripts/run-python-performance.sh --mode pr $(PERF_OLD)
	bash scripts/check-python-performance.sh --mode pr --trend perf-out/trend.csv

perf-release: ## Release: last release tag against new; blocks publication
	bash scripts/run-python-performance.sh --mode release $(PERF_OLD)
	bash scripts/check-python-performance.sh --mode release --trend perf-out/trend.csv
```

`PERF_OLD` is empty in CI, so the runner picks the old code itself (the merge base, or the last release tag). To compare against a chosen commit by hand: `make perf-pr PERF_OLD="--old v1.4.0"`.

## Why each line is there

| Line | Reason |
|---|---|
| No install step | The runner builds both environments with `uv sync --frozen`; the verdict uses the new tree's `.venv/bin/python`, which has scipy from the dev group |
| Two commands, no pipe | A pipe or `|| true` would hide the verdict's exit status; the verdict also writes `perf-out/verdict.txt` |
| `--trend perf-out/trend.csv` | Trend lines for the report and the committed `perf/trend.csv`; they never decide |
| Not in `ci:` or `test:` | Ten or more rounds on two environments take minutes; the comparison is its own job |
