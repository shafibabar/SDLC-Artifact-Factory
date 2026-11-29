# React Component Testing Checklist

Self-contained. Copy into the working notes and tick each line before answering or handing off; any unticked line is said in the answer.

## Setup (once per app)

- [ ] Test tools pinned to exact versions; coverage-v8 matches Vitest; vitest-runner matches StrykerJS core
- [ ] `.nvmrc` and `engines.node` hold the app to Node 22
- [ ] `vitest.config.ts`: jsdom, setup file, `include` of `src/**/*.test.{ts,tsx}` only, v8 coverage over all of `src`, `json` and `json-summary` reporters, 100% lines and branches `perFile`, test-support folders excluded
- [ ] `src/test/`: setup (jest-dom, axe matcher, cleanup, act flag, MSW with a throwing `onUnhandledFrame` and the `afterEach` check), handlers typed from the generated API types, factories, render helper (fresh `QueryClient`, retries off), axe helper
- [ ] `stryker.config.json` and `stryker.recheck.config.json` as templated (`break: null`, json reporter, no incremental, `tsconfigFile` for TypeScript 7)
- [ ] `coverage-exclusions.txt`, `mutation/exclusions.txt`, `mutation/mutant-record.txt` present; the two checkers in `scripts/`
- [ ] Workflows: pull-request coverage job; mutation workflow with `workflow_call`, a monthly or more frequent schedule, no `release:` trigger; the publish job `needs` it
- [ ] `validate-react-test-setup.sh` shows 0 FAIL; each WARN judged

## Each component, hook, store or guard

- [ ] Risk and complexity rated; tangled logic moved out of the view first
- [ ] Test written first and seen failing for the expected reason
- [ ] Queries by role (with name), then label; no test id without a reason
- [ ] Every interaction through user-event
- [ ] Every spec state tested: loading (`delay("infinite")`), empty, error, permission-denied, populated
- [ ] Every validation boundary on both sides
- [ ] Only outside edges faked: network (typed handler), clock, telemetry, missing browser features
- [ ] axe with the WCAG A and AA tags on every state; keyboard and focus asserted by hand where the control needs them
- [ ] What jsdom cannot show is named and left to `react-e2e-testing`

## Verdicts

- [ ] `npm run coverage`: PASS, or WAIVER-NEEDED put to the product owner, or each gap tested
- [ ] Before a release: `npm run mutation`; each survivor killed by a test or checked and recorded; timeouts rechecked; no `NoCoverage` recorded
- [ ] Coverage and mutation reports filled from the checkers' output; waiver rows only after the product owner's review
- [ ] After any change, back to the validator; loop until clean

## The answer

- [ ] The fixed sentences that the question touches (queries, mocks, coverage, mutation, accessibility, jsdom, Node, Pact, reports)
- [ ] One line on what was run; anything not run called unverified
