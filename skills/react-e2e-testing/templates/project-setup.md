# Project Setup: Pins, Configuration, Ignored Files

Self-contained. Copy when adding the browser suite to a React app (a shell with its remotes), or when changing its pins or its Playwright configuration. Every file below ran on 2026-11-30 in the lab of this skill (Node 22.23.5, Playwright 1.65.1, @axe-core/playwright 4.14.1, React 19.3.1, Vite 8.4.0, Module Federation runtime 2.9.4, TypeScript 6.0.3, macOS arm64). The product in the files is a puzzle library: a shell, one remote (the catalogue) and an API; replace its names, keep every setting.

## Files to put in the product

| File | From | Change |
|---|---|---|
| `package.json` | Below: the `devDependencies` and `engines` lines | Keep the exact versions; never `^` or `~` |
| `.nvmrc` | Below | Nothing |
| `.gitignore` | Below: the two e2e lines | Add to the existing file |
| `playwright.config.ts` | Below | Nothing but the browser list's devices, if the product needs others |
| `e2e/support/*.ts`, `e2e/auth.setup.ts` | `./support-files.md` | The identity, nothing else |
| `e2e/support/axe.ts`, `e2e/axe-exclusions.txt` | `./axe-helper.md` | Nothing |
| `e2e/journeys/`, `e2e/smoke/`, `e2e/visual/`, `e2e/must-have.txt`, `e2e/quarantine.txt` | `./journey-specs.md` | Every journey is the product's own |
| `e2e/e2e.conf`, `e2e/values/`, `e2e/web-config.txt` | `./environment-config.md` | Every line |
| `e2e/run-e2e-environment.sh`, `e2e/run-react-e2e-suite.sh`, `e2e/check-react-e2e-run.sh` | `../scripts/` | Nothing |
| `.github/workflows/react-e2e.yml` and the release job | `./workflows.md` | Nothing but the cron minute |

The Vitest configuration is `react-component-testing`'s: its `include` is `src/**/*.test.{ts,tsx}` and it excludes `e2e/**`, because Vitest's default `include` collects `*.spec.ts` anywhere and would run the browser specs in jsdom.

### `package.json`

```json
{
  "name": "puzzle-library-web",
  "private": true,
  "type": "module",
  "engines": { "node": "22" },
  "scripts": {
    "build": "vite build --config shell/vite.config.ts && vite build --config remote/vite.config.ts",
    "typecheck": "tsc --noEmit -p tsconfig.json"
  },
  "dependencies": {
    "@module-federation/runtime": "2.9.4",
    "react": "19.3.1",
    "react-dom": "19.3.1"
  },
  "devDependencies": {
    "@axe-core/playwright": "4.14.1",
    "@playwright/test": "1.65.1",
    "@types/node": "22.20.7",
    "@types/react": "19.3.3",
    "@types/react-dom": "19.3.0",
    "@vitejs/plugin-react": "6.3.0",
    "typescript": "6.0.3",
    "vite": "8.4.0"
  }
}
```

`@axe-core/playwright` needs Node 22.12 or later; `@playwright/test` accepts 20. The Playwright container image is pinned to the same version as `@playwright/test` (`mcr.microsoft.com/playwright:v1.65.1-noble`): with any other version Playwright cannot find the browsers in it.

### `.nvmrc`

```text
22.23.5
```

### `.gitignore`

```text
e2e/.auth/
e2e-evidence/
node_modules/
```

`e2e/.auth/` holds the saved session: a sign-in cookie. It is never committed.

### `playwright.config.ts`

```ts
// playwright.config.ts: the browser suite. Started only by e2e/run-react-e2e-suite.sh,
// inside the run of the throwaway kind cluster (or, for the read-only smoke
// selection, after a promotion).
import { defineConfig, devices, type Project } from "@playwright/test";
import { join } from "node:path";
import { resolveRunTarget } from "./e2e/support/run-target";
import { readQuarantine, titlePattern } from "./e2e/support/quarantine";
import { AUTH_FILE } from "./e2e/support/identity";

const target = resolveRunTarget(); // throws REFUSED before any browser starts
const selection = process.env.E2E_SELECTION ?? "journeys"; // journeys | quarantine | smoke | visual
const release = process.env.E2E_RELEASE_RUN === "1";
const quarantined = titlePattern(readQuarantine("e2e/quarantine.txt"));
const results = process.env.E2E_RESULTS_DIR ?? "e2e-results";

const browsers = [
  { name: "chromium", use: devices["Desktop Chrome"] },
  { name: "firefox", use: devices["Desktop Firefox"] },
  { name: "webkit", use: devices["Desktop Safari"] },
].filter((b) => release || b.name === "chromium"); // Chromium every run; all three on the release run

function projects(): Project[] {
  const setup: Project = { name: "setup", testMatch: /auth\.setup\.ts$/, use: devices["Desktop Chrome"] };
  switch (selection) {
    case "journeys":
    case "quarantine":
      if (selection === "quarantine" && quarantined.length === 0) throw new Error("the quarantine selection was asked for, but e2e/quarantine.txt lists no test");
      return [
        setup,
        ...browsers.map((b) => ({
          name: b.name,
          testDir: "e2e/journeys",
          use: { ...b.use, storageState: AUTH_FILE },
          dependencies: ["setup"],
          ...(selection === "journeys" ? { grepInvert: quarantined.length ? quarantined : undefined } : { grep: quarantined }),
        })),
      ];
    case "smoke":
      return browsers.map((b) => ({ name: `smoke-${b.name}`, testDir: "e2e/smoke", use: b.use }));
    case "visual": {
      // Rendered in Playwright's pinned container (its run-server); the browser's
      // requests go out through this machine, so the run's loopback addresses work.
      const wsEndpoint = process.env.E2E_PLAYWRIGHT_SERVER;
      if (!wsEndpoint) throw new Error("the visual selection needs E2E_PLAYWRIGHT_SERVER: the pinned container's run-server");
      return [
        setup,
        {
          name: "visual-chromium",
          testDir: "e2e/visual",
          dependencies: ["setup"],
          use: { ...devices["Desktop Chrome"], storageState: AUTH_FILE, connectOptions: { wsEndpoint, exposeNetwork: "<loopback>" } },
        },
      ];
    }
    default:
      throw new Error(`unknown selection "${selection}"`);
  }
}

export default defineConfig({
  testDir: "e2e",
  retries: 1, // the one retry test-pyramid allows at end-to-end; a pass on it is flaky, not green
  forbidOnly: true,
  failOnFlakyTests: selection !== "quarantine",
  workers: 1,
  outputDir: join(results, `playwright-${selection}`),
  reporter: [["list"], ["json", { outputFile: join(results, `playwright-${selection}.json`) }]],
  metadata: { runId: target.runId, baseURL: target.web, selection, release },
  expect: {
    timeout: 10_000,
    toHaveScreenshot: { pathTemplate: "{testDir}/{testFileDir}/{testFileName}-snapshots/{arg}-{projectName}{ext}" },
  },
  use: {
    baseURL: target.web,
    trace: "on-first-retry",
    screenshot: "only-on-failure",
  },
  projects: projects(),
});
```

## Why each setting is there

| Setting | Reason | Seen in the lab |
|---|---|---|
| `resolveRunTarget()` at the top | The base URL comes from the run marker, read through the run's kubeconfig; no address from an environment variable | A run id that was not the run's, the caller's kubeconfig, a marker of another run and a non-loopback endpoint were each refused before a browser started |
| `retries: 1` | The one retry `test-pyramid` allows at end-to-end | A test failing only on its first attempt was reported flaky |
| `trace: "on-first-retry"` | Records the retry of a failed test; with `retries: 0` it records nothing | `trace.zip` was written for the retry |
| `forbidOnly: true` | A `test.only` would leave the rest of the suite unrun | The run failed: "item focused with '.only' is not allowed due to the 'forbidOnly' option" |
| `failOnFlakyTests` (off for the quarantine selection only) | A pass on the retry is flaky, not green | Playwright exited 1 with it on and **0** with it off for the same flaky test |
| `workers: 1` | Playwright's CI guidance; wider runs shard (`run-react-e2e-suite.sh journeys --shard=1/2`) | `--workers=3` also ran; each browser kept to its own data |
| Chromium always; all three when `E2E_RELEASE_RUN=1` | Product owner, 2026-11-30 | Nightly: Chromium; release: Chromium, Firefox, WebKit |
| `grepInvert` from `e2e/quarantine.txt` | Quarantine is a list file with an issue and a deadline, never `test.skip` | A listed flaky test was left out of the blocking run and ran in the quarantine selection |
| `reporter: json` into `E2E_RESULTS_DIR` | `check-react-e2e-run.sh` judges the run from it | |
| `metadata: { runId, baseURL }` | The checker compares them with the guarded target | |
| `pathTemplate` without `{platform}` | The approved image does not depend on the machine running the test runner; it is rendered in the pinned container | `catalogue.visual.spec.ts-snapshots/catalogue-visual-chromium.png` |
| `connectOptions` with `exposeNetwork: "<loopback>"` for `visual` | The browser runs in the pinned container; its requests to the run's loopback addresses go out through this machine | A missing image was written and failed; the same page then passed; a 4 px letter-spacing change failed with 721 pixels different |
