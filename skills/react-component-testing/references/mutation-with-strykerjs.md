# Mutation Testing with StrykerJS

Self-contained. Use when setting up, running or judging mutation testing for a React + TypeScript app, triaging a surviving mutant, or deciding when it runs. Decision D048 B, the mutation decisions of 2026-11-28 (#1497) and the React decisions of 2026-11-29 apply exactly as in `go-mutation-test` and `python-mutation-test`. Versions run: `@stryker-mutator/core` and `@stryker-mutator/vitest-runner` 10.1.1 with Vitest 5.1.2 on Node 22.23.5 (lab, 2026-11-29).

## Rules

- **Every planted mutant is killed by a test, or recorded individually with the reason it cannot be** (its change does not alter behaviour). The target is 100%; a percentage target is rejected.
- **Result = (killed + individually recorded) / all planted**, as counts, read from `reports/mutation/mutation.json` (the `json` reporter) by `check-react-mutation.sh`. StrykerJS's mutation score, its `thresholds` and its exit code are never the verdict: its score counts timeouts as detected and leaves compile errors, runtime errors and ignored mutants out.
- **Waiver:** more than 90% and under 100%, the product owner may waive after reviewing every mutant not caught and recording comments; at 90% or below, none. The waiver names the source id (a fingerprint of the code, the StrykerJS and Vitest configs, the record and the exclusions), so a later change voids it.
- **The full run before each release blocks and finishes before publication**: the publishing job `needs` the mutation job; never a `release: published` trigger, which fires after publication. **Scheduled runs between releases report only**, may cover files changed since the last release, monthly by default, more often allowed, never less (`mutation_test_cadence`).
- **Scope: all product code under `src`.** Test files, `src/test/`, `__mocks__`, `__fixtures__`, `*.d.ts`, generated files and type-only files are not mutated and are listed. Anything else left out is an exclusion with a reason for the product owner's approval.
- **Pinned**: core and vitest-runner at the same exact version.

## StrykerJS facts that matter

| Fact | Seen or source |
|---|---|
| Works with Vitest 5.1.2 although its own tests use Vitest 4.1 | Seen: 137 mutants in about 20 s on an M-series Mac |
| With TypeScript 7.0.2 it stops: "ts.parseConfigFileTextToJson is not a function" (it rewrites `tsconfig.json` with the TypeScript 5/6 JavaScript API) | Seen. TypeScript is pinned at 6.0.3 (product owner, 2026-11-30), where StrykerJS ran without any workaround (lab, 2026-11-30); moving to 7 is a later decision, once StrykerJS supports it |
| Exits 0 with survivors when `thresholds.break` is `null` | Seen |
| `// Stryker disable next-line <Mutator>: <reason>` turns mutants into `Ignored`, hidden from the score | Seen; the checker refuses it without an approved `lines` exclusion |
| Files with no mutants (type-only) are absent from the report | Seen (`generated.ts`) |
| The report holds each file's source, the resolved config and each mutant's status, location (line from 1, column from 1) and replacement | Seen |
| `--mutate "file:3-5"` ranges count lines from 1 but columns from 0 | StrykerJS source; the checker prints whole-line ranges |
| The Vitest runner forces coverage off, one worker, no watch | Documentation |
| `--incremental` reuses earlier results | Documentation; never on the release run |

## How each status counts

| StrykerJS status | Counts once | Never |
|---|---|---|
| Killed | Killed | |
| Timeout | Rechecked with a longer limit: Killed then counts killed; Survived then needs a test or an `equivalent` record; Timeout again (or not rechecked) needs a `timeout` record after checking it never finishes | Counted as caught automatically |
| Survived | A new test that kills it, or an `equivalent` record | A `// Stryker disable` comment as the record |
| NoCoverage | A test that reaches it, or an approved exclusion | Recorded |
| CompileError, RuntimeError | A `not-viable` record after checking | Counted automatically |
| Ignored | Only behind an approved exclusion | Silent |
| Pending, or unknown | No result: INVALID | |

## The record, outside the code

`mutation/mutant-record.txt`, one line per mutant no test can kill:

```text
src/components/GameList.tsx:6:15 ArrayDeclaration | equivalent | b3081199d161 | The only query in this QueryClient: the key value changes no behaviour | lab 2026-11-29
```

The fingerprint hashes the file, the mutator, the original code and the replacement; the checker prints it with the line to copy. A record follows its mutant when lines move ("Moved", update the line); it lapses when that code changes. **A record line that matches no planted mutant fails the run and cannot be waived** (seen: renaming the file and changing the query key both made old lines stale). "Hard to test" is not a reason: if any input can tell the mutant apart, write the test.

## Triage, one mutant at a time

1. Read the mutant: file, line, mutator, replacement (`npx stryker run` prints a diff; the report holds `replacement`).
2. Ask which input or interaction would make the mutated code behave differently. Seen in the lab, each fixed by a test, not a record: an empty error message (assert the message), a dropped `content-type` header (the handler refuses other types), the default of one day (submit without changing it), `< 1` turned into `<= 1` (test exactly 1), an aria-label emptied (query the form by its name), a removed `preventDefault()` (check `defaultPrevented`), a removed timer cleanup (re-render before the delay ends), a store filter that removed everything (remove one of two), an unsubscribe that did nothing (assert no call after unsubscribing), the base URL emptied (handlers spell their own URL).
3. Only when no input can tell it apart (seen: the value of the only query key in a client), record it `equivalent`.
4. A timeout: run the recheck the checker prints (`npx stryker run stryker.recheck.config.json --mutate "<file:lines>"`, 60 s limit, writes `reports/mutation/recheck.json`), then judge with `--recheck`. Seen: a telemetry mutant timed out under a 50 ms limit and was killed on the recheck; an infinite loop timed out again and was recorded `timeout`.

## The checker

```text
check-react-mutation.sh --mode release|scheduled [--report reports/mutation/mutation.json] [--recheck reports/mutation/recheck.json]
                        [--record mutation/mutant-record.txt] [--exclusions mutation/exclusions.txt] [--waiver <report.md>] [<project-dir>]
```

| Verdict | Exit (release) | When |
|---|---|---|
| PASS | 0 | Every planted mutant killed or recorded; or above 90% with a matching waiver row |
| FAIL | 1 | 90% or below; or a stale or wrong record line (never waivable) |
| INVALID | 2 | Missing, unreadable or stale report (a file's source differs from disk); an incremental release run; a product file missing from a release run without an exclusion; Pending; an unapproved disable comment, `ignoreStatic`, `excludedMutations` or `ignorers`; a malformed record or exclusion; no mutants |
| WAIVER-NEEDED | 3 | More than 90% and under 100%, no matching waiver row |

`--mode scheduled` exits 0 for PASS, FAIL and WAIVER-NEEDED (report only) and 2 for INVALID; record lines for files outside a changed-files run are not judged.

Seen in the lab: first run 110/124 (StrykerJS's score 88.71%), FAIL; after new tests 122/124, WAIVER-NEEDED, then PASS with a waiver row; with two records, PASS 124/124; after a code change, two stale lines, FAIL; a `NoCoverage` mutant written into the record was refused and the line reported stale; a `// Stryker disable` comment without approval, INVALID; final release run 137/137 (killed 134, recorded 3) while StrykerJS's own score was 98.54%.

## Run time

The lab's 137 mutants took about 20 s locally. A release job has GitHub's six-hour hosted limit (`timeout-minutes: 350`); an app that cannot finish in that time runs one job per package or a self-hosted runner, never a changed-files release run. Unverified: any run on GitHub's Linux runners.
