# Example 1 (lean): Board-Game Café Loans, the Lab That Ran

Self-contained. Read for the simplest real case end to end, and for what each verdict looks like in practice. Everything here was run on 2026-11-29 on macOS (arm64), Node 22.23.5 from the official tarball, Vitest 5.1.2, @vitest/coverage-v8 5.1.2, MSW 3.0.8, jest-axe 11.0.0 with axe-core 4.12.1, Testing Library (react 16.3.3, dom 10.4.2, user-event 14.6.13, jest-dom 8.0.0), jsdom 31.0.1, React 19.3.1, TanStack Query 5.108.4, StrykerJS core and vitest-runner 10.1.1. TypeScript was 7.0.2, under which StrykerJS crashed until a workaround was used; on 2026-11-30 the templates were rerun with TypeScript 6.0.3 (the pinned version) and no workaround: typecheck clean, 38 tests, coverage 75/75 and 37/37 PASS, mutation 137/137 PASS. Not run: GitHub Actions, Linux.

## Input

A lean product: one small React app where café members borrow board games. Spec: a game list (loading, empty, error, permission-denied, populated, "show more" by cursor), a reservation form (name required, 1 to the game's maximum days, Enter submits, telemetry on submit), a debounced search hook, a basket store, a route guard by role, and the API client. Lean gets every rule (D048.2).

## Output

**Files.** Product code under `src/api`, `src/components`, `src/hooks`, `src/store`, `src/routes`, `src/telemetry`; a hand-written stand-in for the generated API types (`src/api/generated.ts`, marked `@generated`); test support in `src/test/` exactly as `../templates/test-support.md`; tests as `../templates/test-skeletons.md`; config as `../templates/project-setup.md` and `../templates/stryker-config.md`.

**Component tests.** 38 tests in 8 files, all passing, 0 skipped. `npm run typecheck` clean (it also caught a missing `jest-axe` type, fixed by `src/test/jest-axe.d.ts`).

**Coverage** (`npm run coverage`):

```text
React coverage check (D048 A), source id …
Tests: 38 ran, 0 skipped or todo (reported, not blocking)
Test support (approved class, not measured): src/test/axe.ts, src/test/factories.ts, src/test/handlers.ts, src/test/render.tsx, src/test/server.ts, src/test/setup.ts
Left out: src/api/generated.ts: generated-code marker
Line coverage: 75/75 lines
Branch coverage: 37/37 branches
Verdict: PASS (every file: every line run and every branch taken)
```

Other verdicts produced on purpose, each with real Vitest output:

| Change | Result |
|---|---|
| The "member without the role" test removed | 68/69 lines, 34/35 branches: WAIVER-NEEDED (exit 3); with one `line coverage` and one `branch coverage` waiver row naming the source id: PASS (exit 0). Vitest itself exited 1 |
| The three error-state tests removed | the list's branches 11/16: FAIL (exit 1), no waiver |
| A component no test imports | counted at 0 lines run; blocks |
| A `.jsx` file outside `coverage.include` | Vitest exit 0; checker INVALID, file not measured |
| `/* v8 ignore next */` over an untested method | Vitest exit 0; checker INVALID, unapproved ignore comment |
| `include` matching nothing (`"Unknown"`) | Vitest exit 0; checker INVALID |
| Running one folder only | INVALID: partial run |
| Editing code after the run | INVALID: stale report |
| A failing test | INVALID: no coverage written |

**Mutation** (StrykerJS; the first three runs were made before the lab's names were changed from a tool library to games; the code was otherwise the same):

| Run | Result | Verdict | StrykerJS's score |
|---|---|---|---|
| 1, at 100% coverage | 110/124 | FAIL (90% or below) | 88.71% |
| 2, after five new tests, two stronger assertions and handlers spelling their own base URL | 122/124 | WAIVER-NEEDED; PASS with a waiver row; PASS 124/124 once the two query-key mutants were recorded | 98.39% |
| 3, query key changed, a page-count module added with one function untested, a `// Stryker disable` comment, limits of 50 ms | INVALID (disable comment unapproved); then, approved: FAIL with 2 stale record lines, 5 NoCoverage, 2 timeouts | 94.81% |
| Recheck at 60 s of the two timeouts | the telemetry mutant was killed (counts killed); the infinite loop timed out again (recorded `timeout`) | |
| Final release run | 137/137 (killed 134, recorded 3) | PASS | 98.54% |

The fourteen survivors of run 1 and what killed them are listed in `../references/mutation-with-strykerjs.md` (triage). The three record lines are in `../templates/records-and-exclusions.md`. The full run took about 20 s.

**Proofs run alongside** (`../references/`): the user-event event order, disabled click, `pointer-events: none`; `fireEvent.change` missing an Enter handler; MSW 3 ignoring `onUnhandledRequest`, `defaults.error()` only printing, a throwing callback giving a 500, the setup file failing the test; relative URLs resolving against `http://localhost:3000/`; `delay("infinite")` holding loading; fake timers hanging user-event and `findBy` unless `shouldAdvanceTime`; the act warning and its fix; axe with tags re-enabling the colour rules (`incomplete`) and passing an 8 px target; snapshots under `CI=true` failing on missing and obsolete entries, `-u` deleting obsolete ones; Vitest's default `include` picking up `*.spec.ts`. The 38 tests also passed on Node 26.13.1 (StrykerJS not run there).

**Validator:** 0 FAIL, 1 WARN (the one `fireEvent` that checks `defaultPrevented`, judged correct).

**Reports for approval:** the coverage report (PASS, no exclusions beyond the generated file and test support) and the mutation report (three recorded mutants, no waiver).
