# Template: Workflows

Self-contained. Copy when wiring the comparison into a product's pipelines. `ci-pipeline` and `cd-pipeline` own the pipelines; these are the workflow this skill adds and the lines the publishing workflow needs. Why each trigger and runner: `../references/runners-and-when.md`.

**Not run on GitHub Actions.** Both files were checked by `validate-python-performance-setup.sh` in this skill's lab, and the make targets they call were run locally (2026-11-29). Action commits: `astral-sh/setup-uv` v10.4.0 from its release (`research/testing/python-benchmark-comparison-official-docs.md`); `actions/checkout` v7.0.1 and `actions/upload-artifact` v7.0.2 as recorded by `go-performance-test`. uv 0.13.10 is the latest release named there; the lab ran 0.13.9. The runner label `perf-runner-01` is an example: use the product's own.

### `.github/workflows/performance.yml`

```yaml
# Performance comparison (python-performance-test). Old and new code are
# benchmarked side by side in one job on one machine; that comparison alone
# decides. Pull requests: GitHub-hosted runner, report only (INVALID still
# fails). Releases: the release workflow calls this as a job its publish job
# needs, on the product team's dedicated self-hosted runner. No paths filter
# (a required check would stay Pending) and no release: trigger (it fires
# after publication).
name: performance
on:
  pull_request:
  workflow_call:
permissions:
  contents: read
concurrency:
  group: performance-${{ github.ref }}
  cancel-in-progress: false
jobs:
  pr-report:
    if: ${{ github.event_name == 'pull_request' }}
    runs-on: ubuntu-26.04
    timeout-minutes: 60
    steps:
      - uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1 # v7.0.1
        with:
          fetch-depth: 0 # the merge base must be in the clone
      - uses: astral-sh/setup-uv@1db35dd8eee11c5894872e0b383ae6c406cf738d # v10.4.0
        with:
          version: "0.13.10"
      - name: Old against new, report only
        run: make perf-pr
      - name: Show the report on the run page
        if: ${{ always() }}
        run: cat perf-out/verdict.txt >> "$GITHUB_STEP_SUMMARY"
      - name: Upload the run
        if: ${{ always() }}
        uses: actions/upload-artifact@cf430e030ddbb5b0abf93d22962f4752f3646cd9 # v7.0.2
        with:
          name: performance-pr-${{ github.run_id }}-${{ github.run_attempt }}
          path: perf-out/
          if-no-files-found: warn
          retention-days: 30

  release-verdict:
    if: ${{ github.event_name != 'pull_request' }}
    runs-on: [self-hosted, perf-runner-01]
    timeout-minutes: 120
    steps:
      - uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1 # v7.0.1
        with:
          fetch-depth: 0 # the last release tag must be in the clone
      - uses: astral-sh/setup-uv@1db35dd8eee11c5894872e0b383ae6c406cf738d # v10.4.0
        with:
          version: "0.13.10"
      - name: Last release against this one (blocks)
        run: make perf-release
      - name: Show the report on the run page
        if: ${{ always() }}
        run: cat perf-out/verdict.txt >> "$GITHUB_STEP_SUMMARY"
      - name: Upload the run
        if: ${{ always() }}
        uses: actions/upload-artifact@cf430e030ddbb5b0abf93d22962f4752f3646cd9 # v7.0.2
        with:
          name: performance-release-${{ github.run_id }}-${{ github.run_attempt }}
          path: perf-out/
          if-no-files-found: warn
          retention-days: 90
```

## In the publishing workflow

Add the job and the `needs` (the rest of the file belongs to `ci-pipeline` and `cd-pipeline`):

### `.github/workflows/release.yml`

```yaml
# The performance lines of the publishing workflow (ci-pipeline and cd-pipeline own the rest).
name: release
on:
  push:
    tags: ["v*"]
permissions:
  contents: read
jobs:
  performance:
    uses: ./.github/workflows/performance.yml
    permissions:
      contents: read
  publish:
    needs: [performance] # a failed, invalid or cancelled comparison means no release
    runs-on: ubuntu-26.04
    permissions:
      contents: write
    steps:
      - run: echo "publish here"
```

## Why each line is there

| Line | Reason |
|---|---|
| `pull_request:` with no `paths:` | A path-filtered required check stays Pending and blocks the merge; `src/**` would also miss `uv.lock`, where a dependency change can slow everything (GitHub's documentation) |
| `if: github.event_name ...` on each job | A job skipped by `if` reports success and does not block (GitHub's documentation); called from `release.yml`, the event is the tag push, so only `release-verdict` runs |
| `runs-on: [self-hosted, perf-runner-01]` | The release verdict runs on the product team's dedicated machine (D048); the verdict also refuses a release run whose `RUNNER_ENVIRONMENT` is not `self-hosted` or whose `RUNNER_NAME` differs from `release_runner` |
| `ubuntu-26.04` for pull requests | Pull-request reports run on GitHub-hosted runners, never on the self-hosted one: a pull request runs its own code, and GitHub warns that self-hosted runners can be persistently compromised that way |
| `setup-uv` with `version:` | uv pinned; it installs the Python that `.python-version` names when the runner lacks it. Never an unpinned `pip install uv` |
| No `setup-python` | uv provides the interpreter for both environments; a second Python on `PATH` is not used by the runner |
| `fetch-depth: 0` | The runner needs the merge base or the last release tag in the clone |
| `needs: [performance]` | The full comparison finishes before publication; anything but PASS means no release |
| `make perf-pr` exits 0 on FAIL | Pull requests are report only (D048); the release run is the gate |
| No `secrets.`, `contents: read` | The run reads the checkout and nothing else |

## What is not verified

- Any of this on GitHub Actions: triggers, the skipped-job behaviour, label routing to a self-hosted runner, and the values of `RUNNER_ENVIRONMENT` and `RUNNER_NAME` there (documented by GitHub; not observed here).
- That `uv sync --frozen` downloads Python 3.14.4 on a runner without it (uv's documented default; not observed here), and uv 0.13.10 itself.
- Run time on a hosted runner (2 or 4 vCPU) or on the product's own machine.
