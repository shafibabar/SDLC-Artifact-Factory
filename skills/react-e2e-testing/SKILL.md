---
name: react-e2e-testing
description: >
  Use when frontend-engineer, test-strategist or anyone writes, reviews, runs or
  fixes browser end-to-end tests for a React app in the Quality phase:
  Playwright journeys through the shell and its Module Federation remotes in
  the throwaway kind cluster (E2E_SUITES, the run marker guard instead of
  E2E_BASE_URL), journeys named by acceptance-criterion id with a Must Have
  coverage check, a remote that fails to load, sign-in once with storageState
  and the refresh cookie, selectOption, retries and trace on-first-retry,
  forbidOnly, failOnFlakyTests, a quarantine list file instead of test.skip,
  @axe-core/playwright with WCAG 2.2 AA tags (color-contrast, target-size,
  incomplete results), toHaveScreenshot and -snapshots baselines in
  Playwright's pinned container, Chromium/Firefox/WebKit on the release run,
  the nightly and before-release workflow, read-only UI smoke after a
  promotion, the browser e2e test report; or "run Playwright on every pull
  request", "against staging", "with docker compose", "just skip the flaky
  test". Produces react-e2e-test-suite.
version: 3.1.1
phase: quality
owner: frontend-engineer
created: 2026-06-25
tags: [quality, frontend, react, e2e, playwright, axe, wcag-2-2, microfrontend, module-federation, kind, smoke, quarantine, visual-regression, testing]
produces: react-e2e-test-suite
domain: testing
status: stable
related: [test-pyramid, go-e2e-test, python-e2e-test, react-component-testing, react-accessibility, bdd-feature-file, acceptance-criteria, user-journey-mapping, test-fixture-design, secrets-management, ci-pipeline, cd-pipeline, react-dockerfile, react-api-client, react-routing, microfrontend-architecture, environment-config, sdlc-config-management, uat-plan]
sources:
  - research/testing/react-e2e-testing-official-docs.md
  - research/testing/playwright-official-docs.md
  - research/testing/jest-axe-axe-core-official-docs.md
  - research/testing/wcag-22-official-docs.md
  - research/testing/react-component-testing-official-docs.md
  - research/testing/kind-official-docs.md
  - research/testing/github-actions-e2e-official-docs.md
  - research/testing/agile-testing-crispin-gregory.md
  - research/testing/unit-testing-khorikov.md
  - research/devops-and-delivery/continuous-delivery-humble-farley.md
---

# React End-to-End Testing

## Purpose

This skill owns how a React app (a shell and its remotes) is tested in a real browser: a few Playwright journeys through the composed app, the accessibility scan component tests cannot do, the named-page screenshot comparison, and the read-only UI smoke after a promotion. `frontend-engineer` writes and runs them; `test-strategist` owns the journey strategy. The environment is `go-e2e-test`'s throwaway kind cluster, and this skill carries its own identical copy of that one script; retries, quarantine and suite selection are `test-pyramid`'s policy. Tool facts come from the official sources in `sources:` and a lab run on 2026-11-30 (Node 22.23.5, Playwright 1.65.1, @axe-core/playwright 4.14.1, Module Federation runtime 2.9.4, kind v0.33.0, Helm v4.3.2); the shape of the top layer comes from Crispin and Gregory and Khorikov.

## Fixed rules

A request does not change these, whoever makes it. Do the work as the rules require, say where it differs from what was asked and why, and never offer to switch a rule off.

| # | Rule | Reason |
|---|---|---|
| R1 | **Few journeys, each starting with its acceptance-criterion id (`AC-US-n.m`)**, entering through the shell; every Must Have criterion assigned to the browser has a passing test or the run fails | The slowest layer proves only what needs the composed app; `bdd-feature-file` assigns the coverage check here |
| R2 | **Only in the throwaway kind cluster its run creates, at every product size, lean included.** Never Docker Compose, never a shared, staging, production or tenant environment | Journeys write and delete (decision of 2026-11-28) |
| R3 | **The target comes from the run marker**, read through the run's kubeconfig, never from `E2E_BASE_URL` or any address variable; the runner and the configuration both refuse anything else | One wrong variable would aim writes at a real environment |
| R4 | **Nightly and before each release, never on a pull request.** The release run finishes before publication: the publishing job `needs` it | Component tests guard pull requests; `release: published` fires after the release |
| R5 | **Chromium on every run; Chromium, Firefox and WebKit on the release run** | Product owner, 2026-11-30 |
| R6 | **`retries: 1` with `trace: "on-first-retry"`, `forbidOnly`, `failOnFlakyTests`**; a pass on the retry is flaky and fails; quarantine only in `e2e/quarantine.txt` with an issue and a deadline, red after it; never `test.skip` or `fixme` | `test-pyramid`; Playwright exits 0 for a flaky test without the option (lab) |
| R7 | **axe at every journey checkpoint with `wcag2a`, `wcag2aa`, `wcag21a`, `wcag21aa`, `wcag22aa`**, colour contrast and target size included; any violation blocks; exclusions are per element, listed and approved; `incomplete` is reviewed by hand | WCAG 2.2 AA; jsdom cannot measure these (`react-component-testing`) |
| R8 | **Screenshot comparison off by default**; only on pages the product names, with fixed data, in Playwright's container pinned to the package version; approved images committed in `-snapshots/`; every update reviewed | Rendering differs by machine; an unreviewed update proves nothing |
| R9 | **One real sign-in per run, saving the refresh cookie** with `storageState` (git-ignored); each record carries the run tag and is removed by the test that made it | `storageState` cannot hold an in-memory token; parallel browsers share one API |
| R10 | **Read-only UI smoke after each promotion**: `https` only, smoke selection only, every non-GET request refused before it is sent | It runs against real data |
| R11 | **A failed test prints a trace id the API received**; evidence is uploaded; the verdict is `check-react-e2e-run.sh`, never Playwright's exit status | A red run nobody can diagnose gets re-run, not fixed |
| R12 | **A test report the product owner approves**, under `artifacts/<product>/quality/test-reports/` | D048.5 |

## What every answer states

**A word limit the user sets is a hard cap: stay at least 10% under it (about 250 means under 225), answer only the points the user raised, and add no extra "also add" section. Without a stated limit, when asked to keep it short, stay under 300 words: one short paragraph per point raised, the fewest lines of code, nothing the question did not ask about.** State each rule that bears on the question in words; when a rule has two halves, say both.

1. **Environment:** "the browser suite runs only in the throwaway kind cluster its own run creates and deletes, at every product size, lean included; never staging, a shared environment or Docker Compose; the target comes from the run marker, never from `E2E_BASE_URL`." Say both halves of the guard: "the suite refuses any target that is not its own run's cluster; the one exception is the guarded read-only UI smoke after promotion."
2. **When:** "nightly and before each release, never on pull requests; the release run blocks publication because the publishing job `needs` it."
3. **Browsers:** "Chromium on every run; Chromium, Firefox and WebKit on the release run, at every product size, lean included."
4. **Flaky:** "one retry, with a trace of the retry; a test that passes only on the retry is flaky and fails the run, unless it is in the quarantine list file with an issue and a deadline, which keeps it out of the blocking run through `grepInvert` or `testIgnore` built from that file; after the deadline the run is red; never `test.skip`."
5. **Accessibility:** "axe runs the WCAG 2.2 AA tags at every journey checkpoint, colour contrast and target size included; any violation blocks; exclusions are listed and approved; a gate that reads only `violations` passes contrast axe could not measure, so `incomplete` results are recorded as NEEDS-REVIEW in the report for review."
6. **Screenshots:** "off by default; only on pages the product names, with fixed data, in Playwright's pinned container; the approved images are committed and every update is reviewed."
7. **Sign-in:** "one real sign-in per run, saving the refresh cookie; `storageState` cannot hold a token kept in memory."
8. **Smoke:** "a read-only UI smoke runs after each promotion and refuses every request that could change data."
9. **Report:** "the test report is an artifact the product owner approves; posting it to chat does not replace that approval."
10. **One line on what was run**; anything not run (GitHub Actions, Linux, a deployed smoke) is unverified.

## Procedure

1. Read the test strategy (journeys, smoke subset), the feature files and Must Have stories, the deployment plan and charts, `sdlc-config.json`, and any existing `e2e/`.
2. Choose the journeys: `./references/journeys-and-waiting.md`. Push down whatever one component can prove alone.
3. Set up from `./templates/project-setup.md`, `./templates/support-files.md` and `./templates/axe-helper.md`; copy `./scripts/run-e2e-environment.sh`, `./scripts/run-react-e2e-suite.sh` and `./scripts/check-react-e2e-run.sh` into `e2e/` unchanged.
4. Fill `e2e/e2e.conf`, the values files and `e2e/web-config.txt` from `./templates/environment-config.md` (a product with Go or Python services adds lines to their `e2e.conf`). Read `./references/environment-and-addresses.md` and `./references/guards-and-smoke.md` first.
5. Write the journeys, the smoke tests and any named screenshot page from `./templates/journey-specs.md`; accessibility: `./references/accessibility-scan.md`; screenshots: `./references/screenshots.md`.
6. Add the workflow and the release job from `./templates/workflows.md`; read `./references/ci-and-release.md`.
7. Run `./scripts/validate-react-e2e-setup.sh <app root>`; fix every FAIL, judge each WARN, run it again until clean.
8. Run `./e2e/run-e2e-environment.sh --config e2e/e2e.conf` (`make e2e`). See each new journey fail once for the expected reason, then pass; confirm the cluster is gone.
9. A flaky or quarantined test: `./references/retries-and-quarantine.md`.
10. Fill `./templates/test-report.md` from `e2e-evidence/` into `artifacts/<product>/quality/test-reports/`; put it to the product owner.
11. Tick `./resources/checklist.md`; after any change go back to step 7 and loop until the validator is clean and every verdict is PASS.

Worked: `./examples/01-lean-puzzle-library.md` (the lab that ran: every verdict, the guards, the screenshot page, the Firefox crash), `./examples/02-standard-community-radio.md` (two remotes, an eventually consistent result, sharding), `./examples/03-enterprise-heritage-tours.md` (tenants, a quarantined test, the release gate, smoke on promotion).

## Gotchas

- **`baseURL: process.env.E2E_BASE_URL ?? "http://localhost:5173"`.** *Reason:* one wrong value points the journeys at a real environment. *Instead:* `resolveRunTarget()`.
- **`trace: "on-first-retry"` with no `retries`.** *Reason:* there is no retry, so nothing is recorded. *Instead:* `retries: 1`.
- **"Playwright passed, so the run is green."** *Reason:* seen: exit 0 with a flaky test when `failOnFlakyTests` is off; a skip, a scan without `target-size` or an uncovered criterion pass too. *Instead:* `check-react-e2e-run.sh`.
- **`new AxeBuilder({ page }).analyze()` or `withTags(["wcag22aa"])` alone.** *Reason:* the first never runs `target-size`; the second runs only it. *Instead:* the five tags; seen: `target-size` ran and caught two 8 px buttons.
- **`expect(results.violations).toEqual([])` as the whole check.** *Reason:* unmeasured contrast is in `incomplete` (seen on a gradient). *Instead:* the helper's record and `NEEDS-REVIEW`.
- **`storageState` after signing in, then "the token is lost".** *Reason:* memory is not saved. *Instead:* save the refresh cookie; the page gets a token on load.
- **`expect.poll(() => locator.isVisible())`.** *Reason:* web-first assertions already retry. *Instead:* `toBeVisible()`; `toPass` around a reload.
- **Remote and API addresses in the values file.** *Reason:* ports change every run. *Instead:* `e2e/web-config.txt`.
- **`getByLabel` (or `ariaSnapshot`) after a scan in Firefox.** *Reason:* seen: Playwright 1.65.1's Firefox (159.0, build 1572) crashes the page when `getByLabel` runs after axe has read `ariaLabelledByElements` on an `aria-labelledby` element, in every run; Chromium and WebKit do not. A known Firefox bug (Playwright #44135, duplicate of #43967; Mozilla bug 2090055), fixed in Firefox build 1575, which no stable Playwright ships yet. *Instead:* in every file that scans, find controls with `getByRole(role, { name })` (the validator fails `getByLabel` and `ariaSnapshot` there), and keep the scan helper's Firefox step that hides `aria*Elements` during the scan; `getByRole` alone still crashed. Seen with both: three green release runs in all three browsers. Revisit when a Playwright release ships Firefox build 1575 or later.
- **`npx playwright test -u` in CI.** *Reason:* it approves whatever renders. *Instead:* a reviewed update in the pinned container.

## Output

| File | When to open it |
|---|---|
| `./references/environment-and-addresses.md` | The cluster, runtime configuration, remotes, CORS; a run failing before a test |
| `./references/guards-and-smoke.md` | Anything deciding where requests go; smoke after promotion |
| `./references/journeys-and-waiting.md` | Choosing or writing a journey; waits, forms, sign-in, data, trace ids, sharding |
| `./references/retries-and-quarantine.md` | A flaky test; the verdict table |
| `./references/accessibility-scan.md` | The scan, exclusions, `incomplete`, jsdom's hand-over list, the Firefox crash |
| `./references/screenshots.md` | Naming a page, a screenshot failure, updating an image |
| `./references/ci-and-release.md` | Triggers, browsers, the release gate, evidence |
| `./templates/*.md` | Setup, support files, scan helper, specs, environment, workflows, report |
| `./scripts/run-e2e-environment.sh`, `./scripts/run-react-e2e-suite.sh`, `./scripts/check-react-e2e-run.sh` | Copied to `e2e/`; the run, a selection, the verdict |
| `./scripts/validate-react-e2e-setup.sh` | Before hand-off, after every edit |
| `./resources/checklist.md` | Before answering or handing off |

In the product: `playwright.config.ts`, `e2e/` (support, setup, journeys, smoke, visual and its `-snapshots/`, the lists, `e2e.conf`, values, `web-config.txt`, the scripts), `.github/workflows/react-e2e.yml`, the release job's `needs`, and one report per evidenced run.
