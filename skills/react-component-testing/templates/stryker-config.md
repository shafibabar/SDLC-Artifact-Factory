# StrykerJS Configuration

Self-contained. Copy both files to the app root when setting up mutation testing. Both ran in the lab on 2026-11-29 with StrykerJS 10.1.1 and Vitest 5.1.2 (`../references/mutation-with-strykerjs.md`).

| Setting | Why |
|---|---|
| `testRunner: "vitest"`, `vitest.related: false` | Runs the same Vitest config; every test is considered for every mutant |
| `mutate` with the negations | All of `src`; never tests or test support. A pattern that matches nothing only prints a warning |
| `reporters` with `json` | The checker reads `reports/mutation/mutation.json` |
| `thresholds.break: null` | StrykerJS's score is not the verdict; `break` would fail a run whose survivors are all recorded |
| `incremental: false` | The release run covers everything from scratch |
| `tsconfigFile` naming no file | StrykerJS 10.1.1 rewrites `tsconfig.json` with the TypeScript 5/6 API and stops under TypeScript 7; with no such file it skips that step |
| No `checkers`, no `ignoreStatic`, no `excludedMutations`, no `ignorers` | Each hides mutants; any of them needs a `setting` exclusion approved by the product owner |

### `stryker.config.json`

```json
{
  "$schema": "./node_modules/@stryker-mutator/core/schema/stryker-schema.json",
  "testRunner": "vitest",
  "vitest": {
    "configFile": "vitest.config.ts",
    "related": false
  },
  "mutate": [
    "src/**/*.{ts,tsx}",
    "!src/**/*.test.{ts,tsx}",
    "!src/**/*.d.ts",
    "!src/test/**",
    "!**/__mocks__/**",
    "!**/__fixtures__/**"
  ],
  "reporters": [
    "clear-text",
    "json"
  ],
  "jsonReporter": {
    "fileName": "reports/mutation/mutation.json"
  },
  "thresholds": {
    "high": 100,
    "low": 99,
    "break": null
  },
  "incremental": false,
  "timeoutMS": 10000,
  "tempDirName": ".stryker-tmp",
  "cleanTempDir": "always",
  "tsconfigFile": "stryker-no-tsconfig.json"
}
```

The recheck configuration: the same, a 60 s limit, and its own report file, so a recheck never overwrites the run it rechecks. The checker prints the command with the lines to recheck.

### `stryker.recheck.config.json`

```json
{
  "$schema": "./node_modules/@stryker-mutator/core/schema/stryker-schema.json",
  "testRunner": "vitest",
  "vitest": {
    "configFile": "vitest.config.ts",
    "related": false
  },
  "mutate": [
    "src/**/*.{ts,tsx}",
    "!src/**/*.test.{ts,tsx}",
    "!src/**/*.d.ts",
    "!src/test/**",
    "!**/__mocks__/**",
    "!**/__fixtures__/**"
  ],
  "reporters": [
    "clear-text",
    "json"
  ],
  "jsonReporter": {
    "fileName": "reports/mutation/recheck.json"
  },
  "thresholds": {
    "high": 100,
    "low": 99,
    "break": null
  },
  "incremental": false,
  "timeoutMS": 60000,
  "tempDirName": ".stryker-tmp",
  "cleanTempDir": "always",
  "tsconfigFile": "stryker-no-tsconfig.json"
}
```
