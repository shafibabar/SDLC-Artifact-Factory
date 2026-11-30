# Coverage and Mutation Gates per Stack

Self-contained. Use when writing or judging a coverage or mutation gate. Facts come from the tools' official documentation (accessed 2026-11-25); nothing here has been run, so a build proves each gate in its own environment first.

## Contents
The rules; waivers and how a result becomes a percentage; coverage: Go, Python, TypeScript; exclusion register; mutation: Gremlins, mutmut, StrykerJS; mutant register.

## The rules

- Coverage: 100% of lines and branches. Only machine-generated code and test support are excluded without per-file approval. Test support is a class approved for every product, listed in every report, never shipped code: Go's `internal/test/` (`go-unit-test`'s gates fail if non-test code imports it), Python's `tests/` (the Python gate lists it itself), React's `src/test/`, `__mocks__` and `__fixtures__`. Every other exclusion is listed with a reason for the product owner's approval.
- Mutation: every planted mutant is caught by a test, or recorded with the reason it cannot be (behaviour unchanged). A timeout or a type-checker rejection counts as caught only after each one is individually checked and recorded with a one-line reason; never automatically.
- The full gate runs all suites in scope. A partial run reports no coverage verdict, so keep thresholds out of shared configuration that partial runs read.
- A missing, stale or empty report is a failure. So is a run that selected zero tests.
- Waiver: line coverage, branch coverage and the mutation result are each judged separately. More than 90% and under 100% fails unless the product owner reviews the gap and waives it with recorded comments; at 90% or below there is no waiver. Testing layers can never be waived, and nothing is waived before it is measured.

## Waivers and percentages

- Compute from counts, never from a printed or rounded figure. Waivable only if `covered x 10 > total x 9` and `covered < total`.
- One result per measure per language, over the whole product after generated code and approved exclusions. Never average measures, languages or packages' percentages: add the counts.
- A failed, partial or untrusted run gives no result, so nothing can be waived.
- The record: measure, language, run, counts, the product owner's comments and review date, in the strategy's Waivers table and in that run's report. A later run needs its own review.

| Measure | Covered | Total | Unverified |
|---|---|---|---|
| Go lines (statement blocks) | Statements in blocks with a non-zero count | Statements in the filtered profile | The notes do not describe the profile's per-block statement counts |
| Go branches | Sum of `gobco` x over packages | Sum of y | Unmeasured cases are outside the total; any unmeasured file or tool failure gives no result |
| Python lines | `num_statements - missing_lines` | `num_statements` | The tool's own total mixes lines and branches: do not use it |
| Python branches | `num_branches - missing_branches` | `num_branches` | How partial branches appear in these two keys |
| TypeScript lines, branches | The coverage report's covered count | Its total count | Counted by `react-component-testing`'s checker, never Vitest's printed figure |
| Mutation, any language | Mutants caught by a failing test, plus those individually checked and recorded | Every planted mutant | The formula is built from per-mutant statuses; no run has checked it |

Mutation: never use a tool's own score. Gremlins efficacy and its JSON total leave out timed-out mutants; mutmut's badge counts timeouts as killed; StrykerJS counts timeouts as detected and leaves compile errors and ignored mutants out. Not-covered and unrecorded mutants stay in the total as uncaught; a not-covered mutant is never recorded (it needs a test of its own package, or an approved exclusion). Statuses that must be fixed (below) make the run give no result.

## Coverage: Go

- `go test -cover` counts statements by source block. It has no branch coverage and does not look inside `&&` or `||`. It does not exclude generated files.
- Line gate: run with `-covermode=atomic -coverpkg=./... -coverprofile=...`; a script drops files carrying the marker `^// Code generated .* DO NOT EDIT\.$`, generated mocks by file name (every file ending `_moq.go`, `mock-generation`), test support and approved exclusions, then fails on any block with a zero count. Never compare the printed percentage: one decimal can show a gap as 100.0%.
- Branch gate: `gobco` (version pinned) with `-branch`, once per package, kept strictly. It has no threshold and exits successfully when coverage is incomplete, so a script requires covered equal to total. Any "no result" blocks the build: a tool error, a panic, `0/0` in a package that has conditions, or an unmeasured file. The remedy is to change the code so it can be measured, or an exception listed for the product owner's approval; never report unmeasured code as passing, never drop to statements only.
- Not measured, stated in every report: `select` (gobco; clause bodies are seen only by the statement gate), `range` loops and zero-iteration loops, boolean expressions outside `if`/`for` conditions and switch cases, functions without conditions in the branch figure.
- Known from the trial (Go 1.27.4, gobco 1.3.4): build-tagged files are silently unmeasured (gobco ignores custom tags), several constructs panic or fail, and it runs package by package only. Each such case is a "no result", so it blocks.

## Coverage: Python

- Set branch measurement on (`--cov-branch` or `branch = true`) and `source` naming the product packages, so unexecuted files appear.
- Gate on the full run with `--cov-fail-under=100` (exact: 99.99 fails). A failure above 90% on a measure goes to waiver review; the flag is never lowered. Keep `fail_under` and `--cov*` flags out of shared configuration: subset runs would fail, and mutation runs would be disturbed.
- A script also requires: branch data present, more than zero statements, no missing lines, missing branches or partial branches.
- coverage.py's default exclusion of `...` placeholder bodies and `if TYPE_CHECKING:` blocks is approved once, as a class: no per-file approval, listed in every report. Every other exclusion (`# pragma: no cover`, always-true loops, each `omit`, `exclude_*`, `partial_*` setting and `no branch` pragma) is listed for approval.

## Coverage: TypeScript (Vitest)

- `coverage.include` is mandatory, or untested files vanish and 100% is hollow.
- Thresholds for lines and branches at 100, per file (never lowered for a waiver); `autoUpdate` off; no negative or glob thresholds that relax the gate.
- Every `exclude` entry, ignore comment (`v8 ignore`, `istanbul ignore`) and `ignoreClassMethods` goes in the register. Playwright runs do not feed these numbers.

## Exclusion register

| Field | Content |
|---|---|
| Path or pattern | The file, block or setting |
| Kind | generated; approved class (test support, Python's `...` bodies and `if TYPE_CHECKING:`); or other |
| Reason | Why a test cannot or should not reach it |
| Approval | Automatic for generated and approved-class rows; otherwise the product owner's approval date, or pending |

It lives in the strategy. Adding an entry edits an approved artifact, which sends it back to the product owner. A pending entry is not yet excluded. A package left out of mutation is an exclusion too.

## Mutation: Go (Gremlins)

- Enable all eleven operators (six are off by default). It lists no statement-removal operator.
- Do not use its thresholds: a threshold of 100 fails even a perfect run. A script reads the JSON from `--output`.
- Fail on a missing report (no result), any lived mutant without a record, or any not-covered mutant (never recorded: write a test of its own package, or an approved exclusion). Timed-out mutants are left out of its ratios: read each mutation's status. Gremlins counts a mutant that does not compile as killed, so the runner rechecks every killed and timed-out one; not-viable and skipped mutants are checked one by one. With no mutants it succeeds and writes nothing.

## Mutation: Python (mutmut 3)

- Surviving mutants do not make `run` exit non-zero. Delete `mutants/` first, run, then parse `mutmut results --all true` (plain `--all` is refused by mutmut 3.8.1); the summary export omits type-check rejections and unchecked mutants.
- Fix, never record (the run gives no result): not checked, skipped, suspicious, segfault, interrupted. A timeout is rechecked at 60 times the tests' estimated time; killed there, it counts as killed. Record after checking: survived (behaviour unchanged), timeout again, caught by type check. No tests: write the test.
- Module-level code, most decorated functions and some other constructs are never mutated: state this limit.

## Mutation: TypeScript (StrykerJS)

- `thresholds.break` is not the verdict (set it to `null`): `react-component-testing`'s checker reads `reports/mutation/mutation.json` and fails on survived without a record and on any no-coverage mutant (never recorded). Pending, runtime error, an empty report or zero mutants give no result.
- It counts timeouts as detected and leaves compile errors out of the score: check and record each. A `// Stryker disable` comment is allowed only as a listed exclusion the product owner approved, with its reason; reject `all`, blocks and empty reasons. List `mutate` negations, excluded mutations, ignorers and `ignoreStatic` in the exclusion register. No incremental mode on the gate.

## Mutant register

One row per mutant not caught by a failing assertion, kept in the mutation report: file and location, mutant type, a fingerprint of the change (lines move), status (equivalent, timeout, type-check rejection), a one-line reason, and who checked it on which date. A hard-to-test mutant is not equivalent: if any input makes the behaviour differ, write the test. Re-check a record when its code changes. A tool proves nothing about faults it never plants.
