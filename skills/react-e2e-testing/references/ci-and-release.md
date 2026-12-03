# When the Browser Suite Runs, and What a Release Waits For

Self-contained. Read when placing the browser suite in the pipelines, reviewing its workflow, or deciding what a release or a promotion waits for. The workflow is `../templates/workflows.md`; `ci-pipeline` and `cd-pipeline` own the pipelines and `test-pyramid` the rule for when each suite runs. Local behaviour was run on 2026-11-30; **nothing here was run on GitHub Actions**.

## When

| Trigger | Runs | Browsers |
|---|---|---|
| Pull request | **Never** the browser suite; component tests (`react-component-testing`) give the feedback | |
| Nightly (`schedule`) | `journeys`, `smoke` and `visual` (if any page is named) in the throwaway cluster | Chromium |
| Before a release | The same, as a job the publishing job `needs`, on the release candidate's images | Chromium, Firefox, WebKit |
| By hand (`workflow_dispatch`) | The same as nightly | Chromium |
| After each promotion | The read-only `smoke` selection against that environment | Chromium |

Product owner, 2026-11-30, as for Go and Python end-to-end tests. A missing night is not a pass: scheduled runs can start late or be dropped under load.

## Before a release means before

`release: types: [published]` starts after the release is public and cannot stop it. The workflow that publishes calls `react-e2e.yml` with `release: true` and the publishing job declares `needs` on it, so a failed or cancelled browser suite means no release. The validator fails a `release:` trigger used as the gate and a publishing job that does not need the suite.

## Least privilege and teardown

- `permissions: contents: read`; no `secrets.`: the suite touches only what the runner creates.
- The environment script tears the cluster down by itself on failure and on interruption; the workflow's last `always()` step deletes the run's cluster by name, and evidence is uploaded with `if: always()`.
- Whether `always()` steps run after a step or job timeout is not documented and was not run (`go-e2e-test` records the same gap).

## Evidence

`e2e-evidence/` holds `run.txt` (versions, each suite line's result), `results/` (`playwright-<selection>.json`, the traces of retried tests, `axe/<selection>/*.json`, `browser-target.json`, `verdict-<selection>.txt`) and, after a failure, every Pod's full log, events and cluster state. Upload it with a run-unique name and a short retention. The test report (`../templates/test-report.md`) is filled from it and goes to the product owner for approval; a chat message or a dashboard does not replace that approval.

## Runner and container notes

- Browsers are installed per run with `npx playwright install --with-deps` (all three only on the release run). Playwright does not recommend caching them.
- The `visual` selection pulls `mcr.microsoft.com/playwright:v<version>-noble` (3.6 GB on disk in the lab) and removes the container afterwards.
- A job-level `container:` is not used: the cluster's ports are on the runner's loopback, and a job container cannot share the host network (`--network` is not allowed in `container.options`).

## Cadence

Nightly is the default; a product that needs more sets it in `sdlc-config.json` (`sdlc-config-management`); only the `cron` line changes. Less often than nightly is not offered.
