# Records, Exclusions and Waiver Rows

Self-contained. Copy the three files when setting up; add a line only after checking it. `check-react-coverage.sh`, `check-react-mutation.sh` and `validate-react-test-setup.sh` read them. These are the lab's files of 2026-11-29.

## The mutant record

One line per planted mutant that no test can kill, copied from the line the checker printed, with the reason written after checking. Never a line for a mutant a test could kill, never for `NoCoverage`. The record lives outside the code: a `// Stryker disable` comment is not a record.

### `mutation/mutant-record.txt`

```text
# Mutant record (react-component-testing): one line per planted mutant that no test can kill.
# <file>:<line>:<column> <Mutator> | equivalent|timeout|not-viable | <fingerprint> | <reason> | <who> <YYYY-MM-DD>
src/components/GameList.tsx:6:15 ArrayDeclaration | equivalent | b3081199d161 | The only query in this QueryClient: the key value changes no behaviour | lab 2026-11-29
src/components/GameList.tsx:6:16 StringLiteral | equivalent | c18430b3d787 | The only query in this QueryClient: the key value changes no behaviour | lab 2026-11-29
src/api/pages.ts:4:38 AssignmentOperator | timeout | 8ade7fecfe7d | shown -= step never reaches total: the loop never ends (timed out again at 60 s) | lab 2026-11-29
```

| Field | Content |
|---|---|
| `<file>:<line>:<column> <Mutator>` | Where StrykerJS planted it; when lines move the checker prints "Moved" and the line is updated |
| Kind | `equivalent`: survived, and no input can tell it apart. `timeout`: timed out again on the 60 s recheck, checked to never finish. `not-viable`: CompileError or RuntimeError, checked |
| Fingerprint | Printed by the checker: file, mutator, original code and replacement. When that code changes, the line is stale and fails the run |
| Reason | One line. "Hard to test" is not a reason |
| `<who> <YYYY-MM-DD>` | Who checked it, and when |

## Mutation exclusions

### `mutation/exclusions.txt`

```text
# Code left out of mutation testing, each approved by the product owner.
# <path> | file|folder|lines <fingerprint>|setting | approved YYYY-MM-DD | <reason>
```

| Kind | Covers |
|---|---|
| `file`, `folder` (path ends with `/`) | Product code under `src` left out of `mutate` |
| `lines <fingerprint>` | One `// Stryker disable` comment line; the fingerprint (printed by the checker and the validator) is a hash of that line, so editing it voids the approval |
| `setting` | `ignoreStatic`, `mutator.excludedMutations` or `ignorers`, by that name |

`pending` in place of `approved YYYY-MM-DD` excludes nothing: the run stays INVALID until the product owner approves.

## Coverage exclusions

### `coverage-exclusions.txt`

```text
# Coverage exclusions (react-component-testing), each approved by the product owner.
# <path> | file|lines <fingerprint> | approved YYYY-MM-DD | <reason>
```

`file` leaves a whole file out; `lines <fingerprint>` approves the coverage-ignore comments of one file (the checker prints the fingerprint). Generated files and test support need no line. The same entries go in the test strategy's exclusion register (`test-pyramid`), where kind is `generated` or `other`.

## Waiver rows

Only after a run ends in WAIVER-NEEDED, and only after the product owner has reviewed the gap. The row goes in that run's report under **Waivers** and in the test strategy's Waivers table, in the table `test-pyramid` defines; pass the report to the checker with `--waiver`.

```text
| Measure | Language | Run | Measured | Product owner comments | Reviewed on |
|---|---|---|---|---|---|
| line coverage | typescript | source <source id> | <covered>/<total> | <the product owner's comments, as given> | <YYYY-MM-DD> |
| branch coverage | typescript | source <source id> | <covered>/<total> | <comments> | <YYYY-MM-DD> |
| mutation | typescript | source <source id> | <caught>/<planted> | <comments> | <YYYY-MM-DD> |
```

- **Run** names the source id the checker printed. Any change to code, tests, configs, the record or the exclusions gives a new id and voids the waiver.
- **Measured** is the exact counts printed, never a percentage. Each failing measure needs its own row.
- At 90% or below there is no waiver. A waiver covers that one result; the next release needs its own review.
