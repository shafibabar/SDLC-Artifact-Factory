---
name: react-mutation-report
version: 1.0.0
phase: quality
owner: frontend-engineer
created: [YYYY-MM-DD]
summary: [One sentence, ≤ 200 chars: app, caught over planted, verdict, recorded mutants and what awaits the product owner]
traces-to: [implement/test-strategy.md, [commit], [source id]]
---

# React Mutation Report for [App]

<!-- Path: artifacts/<product>/quality/test-reports/react-mutation-report.md (one per app and run).
     Fill from check-react-mutation.sh's output for one StrykerJS run. Copy counts exactly; never a percentage target.
     The product owner approves this report. -->

- **Run:** [release / scheduled], commit [sha], [date], Node [version], StrykerJS core and vitest-runner [version], Vitest [version]
- **Source id:** [as printed]
- **Scope:** [whole app / files changed since <tag>: list]
- **Command:** `npm run mutation` [and the recheck command, if run]

## Result

| Planted | Killed by a test | Recorded | Not caught | Result |
|---|---|---|---|---|
| [n] | [n] | [n] (equivalent [n], timeout [n], not-viable [n]) | [n] | [caught]/[planted] |

**Verdict:** [PASS / WAIVER-NEEDED / FAIL / INVALID] (exit [0 / 3 / 1 / 2]; a scheduled run reports only)

StrykerJS's own score, for reference only: [as printed]. It is not the verdict: it counts timeouts as detected and leaves errors and ignored mutants out.

## Not Caught

| Mutant | Status | Next step |
|---|---|---|
| [file:line:column Mutator, or "none"] | [Survived / NoCoverage / Timeout / CompileError / RuntimeError] | [the test that will kill it; NoCoverage is never recorded] |

## Recorded Mutants

| Mutant | Kind | Reason | Checked by, on |
|---|---|---|---|
| [file:line:column Mutator, or "none"] | [equivalent / timeout / not-viable] | [one line] | [who, date] |

## Left Out

| Path | Kind | Reason | Approval |
|---|---|---|---|
| [src/test/…] | test support (approved class) | Never mutated | approved once as a class |
| [file] | generated / type-only | [marker / no runtime code] | automatic |
| [path, lines or setting, or "none"] | other | [reason] | [pending / approved YYYY-MM-DD] |

## Waivers

| Measure | Language | Run | Measured | Product owner comments | Reviewed on |
|---|---|---|---|---|---|
| none | none | none | none | none | none |

<!-- Only after a release run ended in WAIVER-NEEDED (more than 90%) and the product owner reviewed every mutant not caught. -->

**For approval:** [the recorded mutants, any pending exclusion, any waiver requested]
