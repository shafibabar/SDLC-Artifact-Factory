---
name: react-coverage-report
version: 1.0.0
phase: quality
owner: frontend-engineer
created: [YYYY-MM-DD]
summary: [One sentence, ≤ 200 chars: app, line and branch counts, verdict, and what awaits the product owner]
traces-to: [implement/test-strategy.md, [commit], [source id]]
---

# React Coverage Report for [App]

<!-- Path: artifacts/<product>/quality/test-reports/react-coverage-report.md (one per app: shell and each remote).
     Fill from one full `npm run coverage` run. A filtered or failed run gives no verdict.
     Copy the checker's counts exactly; never round; never combine lines and branches. The product owner approves this report. -->

- **Run:** [commit, date, Node, Vitest and @vitest/coverage-v8 versions]
- **Source id:** [as printed by check-react-coverage.sh]
- **Command:** `npm run coverage`
- **Tests:** [ran] ran, [skipped] skipped or todo (reported, not blocking)

## Results

| Measure | Covered | Total | Verdict |
|---|---|---|---|
| Lines | [count] | [count] | [pass / gap / no result] |
| Branches | [count] | [count] | [pass / gap / no result] |

**Verdict:** [PASS / WAIVER-NEEDED / FAIL / INVALID] (exit [0 / 3 / 1 / 2])

**Gaps:** [each file with lines not run and branch arms not taken, and the test that will cover it; or "none"]

**No result:** [the checker's message, or "none". Nothing is waivable; state the change that will make it measurable or the exclusion proposed below.]

## Left Out

| Path | Kind | Reason | Approval |
|---|---|---|---|
| [src/test/…, each file] | test support (approved class) | Shared test harness, never shipped | approved once as a class (2026-11-27) |
| [file, or "none"] | generated | [marker found] | automatic |
| [file or lines and fingerprint, or "none"] | other | [reason] | [pending / approved YYYY-MM-DD] |

## Not Measured

- Which operands of a condition were evaluated beyond the branch arms v8 reports.
- Behaviour only a real browser shows (layout, colour, navigation, virtualised rows, canvas): covered by `react-e2e-testing`.
- Type-only and generated files.
- Whether an assertion would catch a fault: see the mutation report.

## Waivers

| Measure | Language | Run | Measured | Product owner comments | Reviewed on |
|---|---|---|---|---|---|
| none | none | none | none | none | none |

<!-- Add a row only after the product owner reviewed this run's result above 90% and under 100%; one row per failing measure. -->

**For approval:** [exclusions marked pending, any waiver requested, and anything the run could not measure]
