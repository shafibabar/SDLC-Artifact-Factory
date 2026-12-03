# The Coverage Gate (Vitest v8)

Self-contained. Use when setting up, running or reading the React coverage gate, or proposing an exclusion or waiver. The rule is decision D048 A as applied to TypeScript on 2026-11-29; `test-pyramid` owns the cross-stack policy. Versions: Vitest 5.1.2 with `@vitest/coverage-v8` 5.1.2, Node 22.23.5. "Seen" means run in the lab on 2026-11-29.

## The rule

- **100% of lines and 100% of branches, per file, over every file under `src`.** Lines and branches are judged separately; each is a count, never a rounded percentage.
- Left out without a per-file approval, and listed in every report: test files, `*.d.ts`, files carrying a generated-code marker in their leading comments (`@generated`, or "generated" with "DO NOT EDIT"), and test support: `src/test/`, `__mocks__/`, `__fixtures__/` (a class approved once by the product owner, 2026-11-27; test support only, never shipped code). The checker fails (no waiver) when product code imports test support.
- Anything else left out (a file outside `coverage.include`, a `coverage.exclude` entry, a `/* v8 ignore */`, `c8` or `istanbul` ignore comment) is an exclusion with a reason that the product owner approves, in `coverage-exclusions.txt` and the strategy's register.
- **Waivers:** when a measure is more than 90% and under 100%, the product owner may waive it after reviewing the gap and recording comments; at 90% or below there is no waiver. The target stays 100%. A waiver names the source id the checker printed, so any change to the code or tests voids it.
- The verdict comes from one full run of every component test. A filtered run (`vitest run src/routes`) or a failed run gives no result.

## Why Vitest's own result is not the verdict

Seen, with `thresholds: { lines: 100, branches: 100, perFile: true }`:

| Case | Vitest exit | Checker |
|---|---|---|
| A `.jsx` file under `src` outside `coverage.include` | 0 (the file is simply absent) | INVALID: file not measured |
| `/* v8 ignore next */` hiding a method no test calls | 0 | INVALID: unapproved ignore comment |
| `include` matching nothing (summary `pct: "Unknown"`) | 0 | INVALID |
| A file no test imports, inside `include` | 1 | counted at 0 lines run |
| A test fails | 1, and no coverage files written | INVALID |

Vitest still keeps the thresholds (they give quick local feedback and `test-pyramid` requires them), but the build follows the checker.

## Setup (from `../templates/project-setup.md`)

- `coverage.provider: "v8"`, `coverage.include: ["src/**/*.{ts,tsx}"]` (without `include`, files no test imports vanish), `coverage.exclude` listing `**/*.d.ts` and the three test-support folders. Test files, setup files and the config are left out by Vitest itself.
- `coverage.reporter` includes `"json"` (writes `coverage-final.json`) and `"json-summary"` (writes `coverage-summary.json`).
- `thresholds: { lines: 100, branches: 100, perFile: true }`, `autoUpdate` off, no glob thresholds that relax a folder.
- `npm run coverage` = `vitest run --coverage --reporter=default --reporter=json --outputFile.json=coverage/test-results.json; bash scripts/check-react-coverage.sh`. The `;` lets the checker judge even when Vitest exits 1 on a threshold; a failed test still gives INVALID.

## What the checker counts

From `coverage-final.json`, per file: a line is covered when any statement starting on it ran (Istanbul's own line rule); a branch is each arm of each branch (`if`, `? :`, `&&`/`||` operands, `switch` cases). It cross-checks `coverage-summary.json` when present (a mismatch means two runs: INVALID), and reads `test-results.json` (Vitest's JSON reporter) to refuse failed, empty or partial runs. Seen on the lab: 75/75 lines and 37/37 branches, matching Vitest's summary.

```text
check-react-coverage.sh [--coverage-dir coverage] [--source src] [--exclusions coverage-exclusions.txt] [--waiver <report.md>] [<project-dir>]
```

| Verdict | Exit | When |
|---|---|---|
| PASS | 0 | Every line run and every branch taken in every file; or each failing measure above 90% with a matching waiver row |
| FAIL | 1 | A measure at 90% or below; or product code imports test support |
| INVALID | 2 | No result: missing, stale or disagreeing reports, failed, empty or partial run, an unmeasured file, an unapproved exclusion or ignore comment |
| WAIVER-NEEDED | 3 | Under 100%, every failing measure above 90%, no matching waiver row |

Any non-zero exit blocks the build. Seen in the lab: 100% PASS; one test removed gave 68/69 lines and 34/35 branches, WAIVER-NEEDED, then PASS with two waiver rows naming the source id; the error-state tests removed gave 11/16 branches in one file and FAIL; each INVALID case in the table above.

## Not measured, stated in every report

- Which operands of a condition were evaluated beyond the branch arms v8 reports.
- Code that runs only in a real browser (`./what-jsdom-cannot-test.md`).
- Type-only files (no statements) and generated files.
- Whether any assertion would catch a fault: that is mutation testing (`./mutation-with-strykerjs.md`).
