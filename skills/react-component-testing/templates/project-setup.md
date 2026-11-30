# Project Setup: Pins, Node, Vitest

Self-contained. Copy when setting up component tests, coverage and mutation testing in a React + TypeScript app. Every file below is the one the lab ran on 2026-11-29 (Node 22.23.5): 38 component tests passed, coverage PASS at 75/75 lines and 37/37 branches, mutation PASS at 137/137 (`../examples/01-lean-board-game-cafe.md`). Keep your app's own dependencies; add the test tools at exactly these versions, or newer exact versions after rerunning the checks.

- Every test tool is pinned to an exact version (no `^` or `~`): a minor release of Vitest, MSW or StrykerJS has changed behaviour these tests rely on.
- `@vitest/coverage-v8` matches `vitest`; `@stryker-mutator/vitest-runner` matches `@stryker-mutator/core`; `axe-core` matches the exact version jest-axe 11.0.0 depends on (4.12.1).
- TypeScript 6.0.3, exact (product owner, 2026-11-30): StrykerJS 10.1.1 stopped under TypeScript 7.0.2 in the lab; moving to 7 is a later decision, made once StrykerJS supports it.
- Node 22 (product owner, 2026-11-29): `.nvmrc` and `engines`. Node 26 is the active LTS; moving is a later decision.
- The scripts call the two checkers copied from `../scripts/` into the product's `scripts/`. `mutation:scheduled` reads the changed files from `MUTATE` (set by the workflow in `./workflows.md`).

### `package.json`

```json
{
  "name": "web-app",
  "private": true,
  "type": "module",
  "engines": {
    "node": ">=22.12.0 <23"
  },
  "scripts": {
    "test": "vitest run",
    "typecheck": "tsc --noEmit -p tsconfig.json",
    "coverage": "rm -rf coverage; vitest run --coverage --reporter=default --reporter=json --outputFile.json=coverage/test-results.json; bash scripts/check-react-coverage.sh",
    "mutation": "rm -rf reports/mutation && stryker run && bash scripts/check-react-mutation.sh --mode release",
    "mutation:scheduled": "rm -rf reports/mutation && stryker run --mutate \"$MUTATE\" && bash scripts/check-react-mutation.sh --mode scheduled",
    "ci": "npm run typecheck && npm run coverage"
  },
  "dependencies": {
    "@tanstack/react-query": "5.108.4",
    "react": "19.3.1",
    "react-dom": "19.3.1"
  },
  "devDependencies": {
    "@stryker-mutator/core": "10.1.1",
    "@stryker-mutator/vitest-runner": "10.1.1",
    "@testing-library/dom": "10.4.2",
    "@testing-library/jest-dom": "8.0.0",
    "@testing-library/react": "16.3.3",
    "@testing-library/user-event": "14.6.13",
    "@types/react": "19.3.3",
    "@types/react-dom": "19.3.0",
    "@vitejs/plugin-react": "6.3.0",
    "@vitest/coverage-v8": "5.1.2",
    "axe-core": "4.12.1",
    "jest-axe": "11.0.0",
    "jsdom": "31.0.1",
    "msw": "3.0.8",
    "typescript": "6.0.3",
    "vite": "8.4.0",
    "vitest": "5.1.2"
  }
}
```

### `.nvmrc`

```text
22.23.5
```

`vitest.config.ts`: jsdom; one setup file; only `src/**/*.test.{ts,tsx}` (Vitest would otherwise also run Playwright's `*.spec.ts`); v8 coverage over all of `src`, with the JSON reports the checker reads and 100% per file.

### `vitest.config.ts`

```ts
import react from "@vitejs/plugin-react";
import { defineConfig } from "vitest/config";

export default defineConfig({
  plugins: [react()],
  test: {
    environment: "jsdom",
    setupFiles: ["./src/test/setup.ts"],
    include: ["src/**/*.test.{ts,tsx}"],
    exclude: ["**/node_modules/**", "e2e/**", "**/*.spec.ts"],
    restoreMocks: true,
    coverage: {
      provider: "v8",
      include: ["src/**/*.{ts,tsx}"],
      exclude: ["**/*.d.ts", "src/test/**", "**/__mocks__/**", "**/__fixtures__/**"],
      reporter: ["text", "json", "json-summary"],
      reportsDirectory: "coverage",
      thresholds: { lines: 100, branches: 100, perFile: true },
    },
  },
});
```

`tsconfig.json`: `strict`, and test files included, so `npm run typecheck` also checks handlers against the generated API types.

### `tsconfig.json`

```json
{
  "compilerOptions": {
    "target": "ES2022",
    "lib": ["ES2022", "DOM", "DOM.Iterable"],
    "module": "ESNext",
    "moduleResolution": "Bundler",
    "jsx": "react-jsx",
    "strict": true,
    "noUncheckedIndexedAccess": true,
    "skipLibCheck": true,
    "noEmit": true,
    "types": ["vitest/globals"]
  },
  "include": ["src", "vitest.config.ts"]
}
```

`coverage-exclusions.txt` and the StrykerJS files are in `./records-and-exclusions.md` and `./stryker-config.md`.
