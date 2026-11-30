# React End-to-End Test Checklist

Copy and tick before hand-off.

## Journeys
- [ ] Each journey needs the composed app (a remote loaded by the shell, navigation between parts, sign-in, layout); everything one component proves is a component test
- [ ] Each title starts with its criterion id (`AC-US-n.m`); `e2e/must-have.txt` lists the Must Have stories or criteria assigned to the browser
- [ ] A remote-failure journey for every remote
- [ ] Journeys enter through the shell and reach remotes through the shell's links
- [ ] Roles and labels (`{ exact: true }` where a label is a substring of another); `selectOption` for native selects
- [ ] No `waitForTimeout`, no `expect.poll` on the page; `toPass` around a reload for a projection
- [ ] Each new journey was seen to fail for the expected reason
- [ ] Lean still has journeys, in the cluster

## Environment and guards
- [ ] The throwaway kind cluster from `run-e2e-environment.sh` (copied unchanged); no Docker Compose, staging, shared or tenant environment
- [ ] `E2E_RELEASES` lists the API, every remote and the shell; values files change only what `environment-config` allows
- [ ] `e2e/web-config.txt` puts the run's addresses into the runtime configuration; remotes registered at runtime; CORS for the shell's exact origin
- [ ] `playwright.config.ts` takes the base URL from `resolveRunTarget()`; no address variable anywhere
- [ ] Data through the public API or the UI, tagged with `runTag`, removed by `cleanup`
- [ ] `e2e/.auth/` git-ignored; one sign-in in the `setup` project; the refresh cookie is what is saved

## Flaky tests
- [ ] `retries: 1`, `trace: "on-first-retry"`, `forbidOnly: true`, `failOnFlakyTests`
- [ ] No `test.skip`, `test.fixme`, `describe.skip`, `.only`
- [ ] Quarantined tests are lines in `e2e/quarantine.txt` with an issue and a deadline; the report says what is unproven

## Accessibility
- [ ] `checkpoint()` after each step that shows a new state, in every journey and smoke test
- [ ] Five tags, no `disableRules`, no `.options()`; `target-size` ran in every scan
- [ ] Every `incomplete` finding checked by hand and written in the report
- [ ] Each exclusion is one rule on one element with a reason and the product owner's approval

## Screenshots
- [ ] Only named pages, under `e2e/visual/`, with fixed data; approved images committed in `-snapshots/`
- [ ] Rendered in the pinned container (`mcr.microsoft.com/playwright:v<pinned>-noble`); no `--update-snapshots` in any workflow

## Pipeline
- [ ] No pull-request trigger; nightly, by hand, and as a job the publishing job `needs`, with `release: true` (all three browsers)
- [ ] `permissions: contents: read`; no `secrets.`; actions pinned to commits
- [ ] Evidence uploaded with `if: always()`; a last `always()` step deletes the run's cluster
- [ ] The deployment workflow runs the read-only smoke after each promotion with an `https` `E2E_SMOKE_URL`

## Run
- [ ] `validate-react-e2e-setup.sh` has no FAIL; each WARN judged
- [ ] Every selection's verdict is PASS (`e2e-evidence/results/verdict-*.txt`); the cluster is gone afterwards
- [ ] Test report written from `e2e-evidence/`, states what the environment does not prove, put to the product owner
- [ ] Anything not run, including GitHub Actions behaviour, is called unverified
