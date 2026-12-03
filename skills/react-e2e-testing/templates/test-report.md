---
name: react-e2e-test-report-[YYYY-MM-DD]
version: 1.0.0
phase: quality
owner: frontend-engineer
created: [YYYY-MM-DD]
summary: [One sentence, ≤ 200 chars: which browser journeys of the product ran against which commit, in which browsers, and the verdict]
traces-to: [implement/test-strategy.md, implement/features/, [commit or run id]]
---

# Browser End-to-End Test Report: [product], [YYYY-MM-DD]

<!-- Path: artifacts/<product>/quality/test-reports/react-e2e-[YYYY-MM-DD].md, written with Write. The product
     owner approves it. Fill every field from e2e-evidence/: run.txt, results/verdict-*.txt,
     results/playwright-*.json, results/axe/, results/browser-target.json. One report per run put forward
     as evidence (a release, a phase approval). Write "not run" where something did not run. Delete this comment. -->

## Verdict

[PASS | FAIL]. [One line per selection, copied from verdict-<selection>.txt: journeys, smoke, visual.]

A passing run confirms only the journeys listed here, in the browsers listed here. It is a set of checks someone specified, not a statement that the product was tested in every way; unscripted exploratory testing and a screen-reader pass are planned in `uat-plan`.

## Run

| Item | Value |
|---|---|
| Commit | [full sha] |
| Images | [built from this commit / release candidate images, by digest] |
| Trigger | [nightly / before release (version) / by hand] |
| Run id | [gh-(run id)-(attempt), or local-...] |
| Environment | Throwaway kind cluster created for this run and deleted after it; cluster deleted: [yes / no, and why] |
| Target | [web address from browser-target.json]; guarded by the run marker |
| Browsers | [Chromium / Chromium, Firefox, WebKit] |
| Tools | Node [v], Playwright [v], @axe-core/playwright [v], kind [v], Helm [v], kubectl [v], node image [name@digest], Playwright image [tag] |

## Journeys

| Test | Criterion | Browser | First attempt | Retry | Result |
|---|---|---|---|---|---|
| `AC-US-[n.m] [title]` | AC-US-[n.m] | chromium | pass / fail | not needed / pass / fail | passed / **flaky** / **failed** |

Must Have criteria with no passing browser test: [none | each, from the UNCOVERED lines; the gate is red for them].

## Accessibility (WCAG 2.2 AA, axe in the real browser)

| Checkpoint | Browser | Violations | Needs review (incomplete) | target-size ran |
|---|---|---|---|---|
| [test @ checkpoint] | chromium | 0 / [rule on element] | [rule on element, and the result of the manual check] | yes |

Approved exclusions in force: [none | rule, element, reason, approver and date]. An automated scan finds only part of the barriers; the manual pass is in `uat-plan`.

## Read-only smoke

| Test | Browser | Result | Requests refused (not sent) |
|---|---|---|---|
| `smoke: [title]` | chromium | pass / fail | [e.g. POST /api/session/refresh] |

## Screenshot comparison

| Page | Approved image | Result |
|---|---|---|
| [named page] | `[spec]-snapshots/[name]-visual-chromium.png` | pass / fail: [pixels] different / not run |

## Flaky results

A test that failed and then passed on the one retry is flaky, not green.

| Test | Browser | Trace id of the failed attempt | Seen before (runs) | Action |
|---|---|---|---|---|
| [none] | | | | [first flake: recorded / second flake: quarantined, with the issue link] |

## Quarantined tests

A quarantined test proves nothing. Each entry names what is unproven while it is out.

| Test | Issue | Deadline | Result in the quarantine selection | Criteria unproven meanwhile |
|---|---|---|---|---|
| [none] | | | | |

## What this environment does not prove

[For example: one node; no CDN, ingress, certificate or production domain unless a release installs one; three origins on loopback rather than the production hosts; test-only identity and data; one machine's rendering for Chromium, Firefox and WebKit, not every device. Name the layer or environment that proves each, or mark it an open question.]

## Evidence

| Item | Location |
|---|---|
| Playwright JSON, traces of retries, axe results, verdicts | [workflow run URL and artifact name, or local path] |
| Pod logs, events, cluster state (collected only when a step failed) | [location / "not collected: the run passed"] |

## Not run or unverified

[Anything in this report that was not run, with the reason.]

## Approval

| Product owner | Decision | Date | Comments |
|---|---|---|---|
| | approved / rejected | | |
