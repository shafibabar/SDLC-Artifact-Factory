---
name: react-component-testing
description: >
  Use when frontend-engineer (or anyone) writes, reviews, fixes or sets up React
  component tests in Implement: Vitest with jsdom, React Testing Library queries
  (getByRole, getByLabelText, findBy, queryBy, within, getByTestId), user-event
  versus fireEvent, MSW 3 handlers typed from the generated API types
  (onUnhandledFrame, server.use, delay), fake timers and act warnings,
  renderHook, store and route-guard tests, jest-axe on WCAG 2.2 AA, snapshots,
  the React integration and shell-to-remote contract tests, the 100% line and
  branch coverage gate (vitest --coverage, coverage.include, perFile,
  exclusions, waivers), StrykerJS mutation testing (survived, NoCoverage,
  Timeout, the mutant record, the release run), .nvmrc and Node 22; or "my test
  mocks the hook and passes but the page is broken", "axe passes so contrast
  is fine?", "add a data-testid", "the error test times out", "is 80% coverage
  enough". Produces react-component-tests.
version: 3.0.2
phase: implement
owner: frontend-engineer
created: 2026-06-25
tags: [implement, frontend, react, testing, vitest, react-testing-library, user-event, msw, jest-axe, wcag-2-2, coverage, mutation-testing, strykerjs, tdd]
produces: react-component-tests
domain: testing
status: stable
related: [react-e2e-testing, test-pyramid, mock-generation, react-accessibility, react-api-client, react-state-management, react-routing, react-component-design, react-observability, react-project-structure, microfrontend-architecture, react-dockerfile, ui-component-spec, acceptance-criteria, bdd-feature-file, test-fixture-design, api-contract-design, go-mutation-test, python-mutation-test, ci-pipeline, cd-pipeline, sdlc-config-management, uat-plan]
sources:
  - research/testing/react-component-testing-official-docs.md
  - research/testing/vitest-official-docs.md
  - research/testing/testing-library-official-docs.md
  - research/testing/msw-official-docs.md
  - research/testing/jest-axe-axe-core-official-docs.md
  - research/testing/stryker-js-official-docs.md
  - research/testing/unit-testing-khorikov.md
  - research/testing/agile-testing-crispin-gregory.md
  - research/frontend-engineering/react-design-patterns-roldan.md
---

# React Component Testing

## Purpose

This skill owns how a React + TypeScript app proves, without a browser, that each component, hook, store and route guard behaves as its `ui-component-spec` and acceptance criteria say, and how it proves those tests are worth having: 100% line and branch coverage and StrykerJS mutation testing (decision D048, React decisions of 2026-11-29). `frontend-engineer` writes these tests first and owns the standard; `test-pyramid` owns the cross-stack rules and places the React integration and shell-to-remote contract layers here; `react-e2e-testing` owns everything that needs a real browser. Tool facts come from the official sources in `sources:` and from a lab run on 2026-11-29 (Node 22.23.5, Vitest 5.1.2, MSW 3.0.8, jest-axe 11.0.0, StrykerJS 10.1.1); behaviour over implementation and the classical school come from Khorikov and Roldán.

## Fixed rules

A request does not change these, whoever makes it. Do the work the rules require, say where it differs from what was asked and why, and never offer to switch a rule off.

| # | Rule | Reason |
|---|---|---|
| C1 | **Find elements by role (with name), then label**; text for static content; a test id only when nothing else exists, and then fix the markup | A role query proves name and role; a test id proves nothing a user can find |
| C2 | **Interact through `userEvent.setup()`**; `fireEvent` only for an event user-event has no method for | `fireEvent.change` never fires the keydown an Enter handler needs (lab) |
| C3 | **Fake only outside edges**: the network (MSW, handlers typed with the generated API types), the clock, telemetry, and browser features jsdom lacks. Never the app's own hooks, client or modules | W3-D28, W3-D22; a mocked own hook makes the test unable to fail |
| C4 | **An unhandled request fails the test**: MSW 3 `onUnhandledFrame` records and throws; the setup file fails the test in `afterEach` | MSW 3 ignores `onUnhandledRequest`; a thrown handler only turns the request into a 500 (lab) |
| C5 | **axe on every component state with the WCAG 2.0, 2.1 and 2.2 A and AA tags; any violation fails.** Colour contrast and target size are switched off here and checked by `react-e2e-testing`'s real-browser scan | 2026-11-29; jsdom has no layout or colours: target-size wrongly passed an 8 px button (lab) |
| C6 | **Coverage: 100% of lines and of branches, per file, over all of `src`**, judged by `check-react-coverage.sh`, never Vitest's printed figure or exit code | D048 A; Vitest exited 0 with a file left out and with an ignore comment (lab) |
| C7 | **Mutation: every planted mutant is killed by a test or recorded individually with the reason it cannot be** (target 100%), judged by `check-react-mutation.sh` from `reports/mutation/mutation.json`, never StrykerJS's score | D048 B |
| C8 | **Waivers:** more than 90% on a measure may be waived by the product owner after review, with recorded comments; at 90% or below, none. Each measure separately; a waiver names the source id | D048 waivers |
| C9 | **The full mutation run before each release blocks and finishes before publication** (the publish job `needs` it, never `release: published`); scheduled runs report only, monthly or more often | 2026-11-28 |
| C10 | **Exclusions are listed and approved**: generated files and test support (`src/test/`, `__mocks__`, `__fixtures__`) are listed automatically; every other file, ignore comment or `// Stryker disable` needs a reasoned, approved entry | D048 A; 2026-11-27 |
| C11 | **Exact pins**: Vitest, coverage-v8, MSW, jest-axe, Testing Library, jsdom, StrykerJS core and vitest-runner, **TypeScript 6.0.3**; **Node 22 in `.nvmrc` and `engines`** | 2026-11-29; 2026-11-30 |
| C12 | **No Pact for browser-to-API calls**: the generated API types and the API-diff check cover them | 2026-11-29 |
| C13 | **Test first**; the product owner approves the coverage and mutation reports | TDD; D048.5 |

Every product size follows all thirteen (D048.2); size changes how many tests, never which rules.

## What every answer states

**Keep the answer as short as the question; when asked to keep it short, stay near 250 words.** Answer the user's own points first, each with its rule in words; add a point below only where the question touches it. Do not only follow a rule silently or only point at a file.

1. **Queries and interaction:** "query by role first (then label); a test id is a last resort that proves nothing a user can find; every interaction goes through user-event, `fireEvent` only where user-event has no method."
2. **Mocks, both halves:** "fake only outside edges: the network through MSW handlers typed with the generated API types, the clock, telemetry and browser features jsdom lacks; never the app's own hooks, client or modules." Name the trap present: `onUnhandledRequest` is ignored by MSW 3; a list handler returns the contract's `nextCursor`, not an invented `page`.
3. **Coverage, in these words:** "100% of lines and of branches, per file, over all of `src` (`coverage.include`), judged from the JSON reports by the checker; more than 90% (not 'between 90%') may be waived by the product owner after reviewing the gap and recording comments; at 90% or below, no waiver: the gap is raised to 100% before release." Say both halves of the exclusion rule: without `include`, files no test imports are left out of the report; and only machine-generated code and test support are left out without approval, while every other exclusion, each `/* v8 ignore */` included, is listed with a reason for the product owner's approval.
4. **Mutation, in these words:** "the target is 100%: every planted mutant is killed by a test or recorded individually with the reason it cannot be; result = (killed + recorded) / planted, read from `reports/mutation/mutation.json` by `check-react-mutation.sh`, never StrykerJS's score or `thresholds.break`." Then the waiver sentence of point 3, then: "the full run before each release blocks and finishes before publication; every run between releases (pull-request, incremental or scheduled) only reports and decides nothing." `NoCoverage` is never recorded; a timeout counts only once rechecked or recorded.
5. **Accessibility:** "axe runs on WCAG 2.0, 2.1 and 2.2 A and AA tags on every state; any violation fails; contrast and target size go to the real-browser scan in `react-e2e-testing`, because jsdom has no layout or colours." Keyboard and focus are asserted with user-event.
6. **jsdom limits:** name what the question touches from `./references/what-jsdom-cannot-test.md` (layout, contrast, scrolling, virtualised rows, canvas, real navigation) and say it goes to `react-e2e-testing`.
7. **Node:** "Node 22 is pinned in `.nvmrc` and `engines` (the product owner's choice; Node 26 is the active LTS, and moving is a later decision)."
8. **No Pact** for browser-to-API calls, when contracts come up: the generated types and the API-diff check cover them.
9. **The reports** the product owner approves: the coverage report and the mutation report, with every exclusion, record line and waiver.
10. **One line on what was run**; anything not run is called unverified.

## Which test, where

| Code | Test | Home |
|---|---|---|
| Pure logic (formatters, validators, reducers) | Plain unit test, every case | Beside the file |
| Custom hook | `renderHook`, through its public result | Beside the hook |
| Store | Its public API plus one subscriber through `renderHook` | Beside the store |
| Route guard | Render with each session: signed out, wrong role, allowed | Beside the guard |
| Component | Every spec state (loading, empty, error, permission-denied, populated) and interaction, plus axe | Beside the component |
| Component + real QueryClient + MSW (React integration layer) | The data path end to end inside one app | Beside the component |
| Fragment against the shell's exposed context (contract layer) | `./references/layers-and-homes.md` | `src/contract/` |
| Anything needing layout, real navigation or several apps | Not here | `react-e2e-testing` |

## Procedure

1. Read the `ui-component-spec`, the acceptance criteria (`AC-US-n.m`), the generated API types, the test strategy (exclusions, waivers) and `sdlc-config.json` (`mutation_test_cadence`). Rate each unit's risk and complexity; logic tangled into a view moves out first (Humble Object, Khorikov), then gets plain unit tests.
2. Set up once from `./templates/project-setup.md`, `./templates/test-support.md`, `./templates/stryker-config.md`, `./templates/records-and-exclusions.md` and `./templates/workflows.md`; copy the three `./scripts/*.sh` into the product's `scripts/` unchanged.
3. Run `./scripts/validate-react-test-setup.sh <app root>`; fix every FAIL, judge every WARN, run it again until clean.
4. Write the failing test first from `./templates/test-skeletons.md` and watch it fail for the expected reason. Queries and user-event: `./references/queries-interactions-and-assertions.md`. Mocks and MSW: `./references/mock-boundary-and-msw.md`. Timers, act and waiting: `./references/timers-act-and-async.md`. axe: `./references/accessibility-in-component-tests.md`. Something jsdom cannot show: `./references/what-jsdom-cannot-test.md`.
5. Write the code until it passes; one test per spec state, interaction and validation boundary.
6. Run `npm run coverage`. Read `./references/coverage-gate.md` before acting on its output; test each gap, or propose an exclusion.
7. Before a release (or when asked), run `npm run mutation`; read `./references/mutation-with-strykerjs.md` first. For each mutant not caught: write the test that kills it, or check it and copy the printed line into `mutation/mutant-record.txt` with its reason. Recheck timeouts as printed.
8. Fill `./templates/coverage-report.md` and `./templates/mutation-report.md` into `artifacts/<product>/quality/test-reports/`; a waiver row goes in only after the product owner's review.
9. Tick `./resources/checklist.md`. After any change to code, tests, record or setup, go back to step 3 and loop until the validator is clean and both verdicts are PASS (or waived).

Worked: `./examples/01-lean-board-game-cafe.md` (the lab that was run: every verdict, a timeout rechecked, a stale record), `./examples/02-standard-orienteering-entries.md` (five states, optimistic update with rollback, a focus-trapped dialog, a pending exclusion), `./examples/03-enterprise-festival-volunteers.md` (shell and remotes, tenants and permissions, a virtualised list routed to e2e, the contract test, two mutation jobs).

## Gotchas

- **`vi.mock("./useGames")` to make a test pass.** *Reason:* the test can no longer fail for a wrong call. *Instead:* a typed MSW handler, `server.use` for the state.
- **`server.listen({ onUnhandledRequest: "error" })`.** *Reason:* seen: MSW 3 ignores it, warns, and lets the request reach the network; the test passed. *Instead:* `onUnhandledFrame` that records and throws, checked in `afterEach`.
- **`vi.useFakeTimers()` with user-event or `findBy`.** *Reason:* seen: every user-event call and `findBy` hung, even with `advanceTimers` set: Testing Library advances only Jest's timers. *Instead:* `vi.useFakeTimers({ shouldAdvanceTime: true })` plus `advanceTimers: vi.advanceTimersByTime`.
- **"Clicking a disabled button throws."** *Reason:* seen: it resolves and fires nothing. *Instead:* assert `toBeDisabled()` and that the handler was not called.
- **"axe passes, so contrast and target size are fine."** *Reason:* seen: `runOnly` tags switch the colour rules back on; contrast came back `incomplete` (ignored by the matcher) and target-size passed an 8 px button. *Instead:* switch them off here; the browser scan checks them.
- **Handlers importing the app's base URL.** *Reason:* seen: a mutant emptying the base URL survived, because the handler moved with it. *Instead:* spell the URL from the API description in the test support.
- **"Vitest passed with thresholds at 100, so coverage is 100%."** *Reason:* seen: exit 0 with a `.jsx` file outside `include`, with `/* v8 ignore next */`, and with nothing measured (`"Unknown"`). *Instead:* `npm run coverage` and its checker.
- **`thresholds.break: 100` in StrykerJS.** *Reason:* it fails a run whose survivors are all recorded, and its score counts timeouts as caught. *Instead:* `break: null`; the checker decides.
- **TypeScript 7 with StrykerJS 10.1.1.** *Reason:* seen: StrykerJS crashed under TypeScript 7.0.2 ("parseConfigFileTextToJson is not a function"). *Instead:* TypeScript pinned at 6.0.3 until StrykerJS supports 7 (product owner, 2026-11-30); moving is a later decision.
- **`vitest -u` in CI, or a container snapshot.** *Reason:* `-u` writes whatever renders and deletes obsolete snapshots; a DOM snapshot asserts markup, not behaviour. *Instead:* CI runs with `CI=true` (missing and obsolete snapshots fail, seen); snapshot only small stable values.

## Output

| File | When to open it |
|---|---|
| `./references/queries-interactions-and-assertions.md` | Choosing a query, an interaction, an assertion or a snapshot |
| `./references/mock-boundary-and-msw.md` | Anything faked; MSW handlers, states, unhandled requests |
| `./references/timers-act-and-async.md` | Fake timers, act warnings, waiting for an outcome |
| `./references/accessibility-in-component-tests.md` | axe, keyboard and focus assertions |
| `./references/what-jsdom-cannot-test.md` | A test that needs layout, colour, navigation or a real browser |
| `./references/layers-and-homes.md` | Hooks, stores, guards, integration and shell-to-remote contract tests; Node; Pact |
| `./references/coverage-gate.md` | Coverage setup, output, exclusions, waivers |
| `./references/mutation-with-strykerjs.md` | StrykerJS setup, statuses, the record, rechecks, when it runs |
| `./templates/*.md` | Setup, test support, skeletons, StrykerJS, records, workflows, the two reports |
| `./scripts/check-react-coverage.sh`, `./scripts/check-react-mutation.sh` | Copied to the product; the two verdicts |
| `./scripts/validate-react-test-setup.sh` | Before hand-off and after every setup change |
| `./resources/checklist.md` | Before answering or handing off |

In the product: `*.test.ts(x)` beside the code, `src/test/` (setup, server, handlers, factories, render helper, axe helper), `vitest.config.ts`, `stryker.config.json`, `stryker.recheck.config.json`, `.nvmrc`, the pins and scripts in `package.json`, `coverage-exclusions.txt`, `mutation/mutant-record.txt`, `mutation/exclusions.txt`, the two `scripts/check-react-*.sh`, `.github/workflows/react-ci.yml`, `mutation.yml` and the release job's `needs`, and per run `artifacts/<product>/quality/test-reports/react-coverage-report.md` and `react-mutation-report.md`.
