# Guards: Where the Browser Suite May Send Requests

Self-contained. Read before writing or reviewing anything that decides where browser tests go: the configuration's base URL, the runner, a seeding helper, the smoke selection, a workflow. Each guard is code, and each refusal below was run on 2026-11-30 (Playwright 1.65.1, kubectl v1.36.1, kind v0.33.0).

## Journeys start only against the cluster their run created

Two places check, so neither a hand-started `npx playwright test` nor the runner can be aimed elsewhere: `run-react-e2e-suite.sh` (before Playwright, writing `browser-target.json`) and `resolveRunTarget()` at the top of `playwright.config.ts`. Both read only `E2E_RUN_ID` and `E2E_KUBECONFIG`, which the environment script sets, and run `kubectl` with that kubeconfig and the context `kind-e2e-<run id>`. **No address is read from an environment variable**: `E2E_BASE_URL` and the `E2E_ADDR_<NAME>` variables the environment script exports are ignored.

| Refused when | Seen |
|---|---|
| Started by hand, nothing set | `REFUSED: E2E_RUN_ID is not set` (or, with `E2E_SMOKE_URL` exported, "only the read-only smoke selection may run") |
| Another run's id | `REFUSED: the run's kubeconfig has no context kind-e2e-someone-else` (exit 3) |
| The caller's own kubeconfig | `REFUSED: E2E_KUBECONFIG is the caller's own kubeconfig, not the run's` (exit 3) |
| The context's API server is not on this machine | `the API server ... is not on this machine` |
| No marker, or a marker of another run | `REFUSED: run marker says run "someone-else", this run is "lab1502-a2"`, from the configuration and the runner |
| A marker endpoint that is not loopback | `REFUSED: endpoint endpoint.web "10.0.0.7:80" is not a loopback address and port` |
| A Playwright argument that changes the verdict | `REFUSED: --retries=3 changes what the verdict means` (also `--update-snapshots`, `--grep`, `--project`, `--last-failed`, `--pass-with-no-tests`) |

`check-react-e2e-run.sh` then compares the base URL and run id Playwright recorded (`metadata`) with `browser-target.json` and `--run-id`, and fails with `TARGET` on any difference.

A loopback address alone is not proof (a developer's port-forward to staging is also on `127.0.0.1`); the link that counts is "this address is in the marker of the cluster this run created".

## Seeding and removal stay on the run's API

The `api` fixture takes the API's address from the marker and refuses a full URL or `//`. Test data is created through the product's public API or through the UI, carries the run tag, and is removed by the `cleanup` fixture (newest first, errors fail the test). A direct database write belongs to `go-e2e-test`'s seeding rules and only inside the throwaway cluster. A copy of real customer data is a question for the product owner (`test-fixture-design`).

## The read-only UI smoke

The smoke selection (`e2e/smoke/`) is the only one that may address a deployed environment, after a promotion (product owner, 2026-11-30):

- `E2E_SMOKE_URL` must be `https`; with it and no run, any selection but `smoke` is refused (seen: exit 3 for `http://…`, exit 3 for `journeys`).
- In the smoke selection every request that is not GET or HEAD is aborted **before it is sent** and listed as a `refused-request` annotation. Seen: the shell's `POST /api/session/refresh` on load was refused; the page still rendered signed out and the test passed.
- Smoke tests need no data of their own and sign nobody in. A check that needs a write is not smoke; it runs in the cluster.
- The same selection also runs inside every cluster run, so a smoke test that tries to write is caught there first.

Not run against a deployed environment for this skill: the deployed path is unverified.

## What the guards do not cover

- Deliberate intent: someone who plants a marker in another cluster and points the kubeconfig at it.
- What a smoke test reads: reading can still expose another tenant's data; the smoke user's scope is the deployment's concern.
- The product's own side effects inside the cluster (an e-mail it really sends): point those at a stand-in in the values file.
