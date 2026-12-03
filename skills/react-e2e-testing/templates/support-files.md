# Support Files: Target Guard, Quarantine List, Fixtures, Sign-in

Self-contained. Copy unchanged (only `identity.ts` is the product's) when setting up the browser suite. Each ran in the lab of this skill on 2026-11-30 with Playwright 1.65.1.

### `e2e/support/run-target.ts`

```ts
// e2e/support/run-target.ts: where the browser suite may send requests.
// In a run it reads the run marker of the throwaway kind cluster through the
// run's own kubeconfig, and nothing else: no address comes from an environment
// variable. After a promotion it allows the one deployed address the pipeline
// names, for the read-only smoke selection only.
import { execFileSync } from "node:child_process";
import { homedir } from "node:os";
import { delimiter, resolve } from "node:path";

export type RunTarget = {
  mode: "run" | "smoke";
  runId: string;
  web: string; // the shell's origin, e.g. http://127.0.0.1:54321
  endpoints: Record<string, string>; // name -> origin
};

function refuse(reason: string): never {
  throw new Error(`REFUSED: ${reason}`);
}

const LOOPBACK = /^127\.0\.0\.1:\d{1,5}$/;

export function resolveRunTarget(env: NodeJS.ProcessEnv = process.env): RunTarget {
  const selection = env.E2E_SELECTION ?? "journeys";
  if (env.E2E_SMOKE_URL && !env.E2E_RUN_ID) {
    if (selection !== "smoke") refuse(`E2E_SMOKE_URL is set, so only the read-only smoke selection may run, not "${selection}"`);
    const url = new URL(env.E2E_SMOKE_URL);
    if (url.protocol !== "https:") refuse(`a deployed smoke target must be https, not ${url.origin}`);
    return { mode: "smoke", runId: "", web: url.origin, endpoints: {} };
  }
  const runId = env.E2E_RUN_ID;
  const kubeconfig = env.E2E_KUBECONFIG;
  if (!runId) refuse("E2E_RUN_ID is not set: start the suite through the environment script (make e2e)");
  if (!/^[a-z0-9][a-z0-9-]{0,39}$/.test(runId)) refuse(`run id "${runId}" is not one the environment script makes`);
  if (!kubeconfig) refuse("E2E_KUBECONFIG is not set: start the suite through the environment script (make e2e)");
  const own = [resolve(homedir(), ".kube", "config"), ...(env.KUBECONFIG ?? "").split(delimiter).filter(Boolean).map((p) => resolve(p))];
  if (own.includes(resolve(kubeconfig))) refuse("E2E_KUBECONFIG is the caller's own kubeconfig, not the run's");
  const context = `kind-e2e-${runId}`;
  const kubectl = (...args: string[]) =>
    execFileSync("kubectl", ["--kubeconfig", kubeconfig, "--context", context, ...args], {
      encoding: "utf8",
      stdio: ["ignore", "pipe", "pipe"],
      timeout: 30_000,
    });
  let server: string;
  try {
    server = kubectl("config", "view", "--minify", "-o", "jsonpath={.clusters[0].cluster.server}").trim();
  } catch {
    refuse(`the run's kubeconfig has no context ${context}`);
  }
  if (!/^https:\/\/127\.0\.0\.1:\d+$/.test(server)) refuse(`the API server "${server}" is not on this machine`);
  let data: Record<string, string>;
  try {
    data = JSON.parse(kubectl("get", "configmap", "e2e-run-marker", "-n", "default", "-o", "json")).data ?? {};
  } catch {
    refuse("this cluster carries no run marker, so this run did not create it");
  }
  if (data["run-id"] !== runId) refuse(`run marker says run "${data["run-id"]}", this run is "${runId}"`);
  const endpoints: Record<string, string> = {};
  for (const [key, value] of Object.entries(data)) {
    if (!key.startsWith("endpoint.")) continue;
    if (!LOOPBACK.test(value)) refuse(`endpoint ${key} "${value}" is not a loopback address and port`);
    endpoints[key.slice("endpoint.".length)] = `http://${value}`;
  }
  const webName = env.E2E_WEB_ENDPOINT ?? "web";
  if (!endpoints[webName]) refuse(`the run marker has no endpoint "${webName}" for the web shell`);
  return { mode: "run", runId, web: endpoints[webName], endpoints };
}
```

The guard reads two values the environment script sets, `E2E_RUN_ID` and `E2E_KUBECONFIG`, and runs `kubectl` with that kubeconfig and the context `kind-e2e-<run id>` only. `run-react-e2e-suite.sh` runs the same checks before Playwright starts and writes the result to `browser-target.json`; the configuration checks again, so a hand-started `npx playwright test` is refused too. After a promotion the smoke selection may name one `https` address in `E2E_SMOKE_URL`, and nothing else may.

### `e2e/support/quarantine.ts`

```ts
// e2e/support/quarantine.ts: the quarantine list file. One line per test:
//   <full test title> | <issue URL> | <deadline YYYY-MM-DD>
// A malformed line or a passed deadline stops the run before any test starts.
import { existsSync, readFileSync } from "node:fs";

export type QuarantineEntry = { title: string; issue: string; deadline: string };

export function readQuarantine(path: string, today = new Date().toISOString().slice(0, 10)): QuarantineEntry[] {
  if (!existsSync(path)) return [];
  const entries: QuarantineEntry[] = [];
  readFileSync(path, "utf8").split("\n").forEach((raw, index) => {
    const line = raw.trim();
    if (!line || line.startsWith("#")) return;
    const [title, issue, deadline, ...rest] = line.split("|").map((part) => part.trim());
    if (!title || !/^https?:\/\/\S+$/.test(issue ?? "") || !/^\d{4}-\d{2}-\d{2}$/.test(deadline ?? "") || rest.length)
      throw new Error(`${path}:${index + 1}: needs "<test title> | <issue URL> | <deadline YYYY-MM-DD>"`);
    if (deadline < today) throw new Error(`${path}:${index + 1}: quarantine of "${title}" ended on ${deadline}: fix it or delete it with a record`);
    entries.push({ title, issue, deadline });
  });
  return entries;
}

const escape = (text: string) => text.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");

// Playwright matches grep against "<project> <file> <describe> <title> <tags>".
export function titlePattern(entries: QuarantineEntry[]): RegExp[] {
  return entries.map((entry) => new RegExp(`(^|\\s)${escape(entry.title)}(\\s|$)`));
}
```

### `e2e/support/identity.ts`

```ts
// Test-only identity, set by the end-to-end values file of the API. Not a secret:
// it exists only inside the throwaway cluster.
// The saved session (the refresh cookie). Git-ignored: e2e/.auth/ is in .gitignore.
export const AUTH_FILE = "e2e/.auth/session.json";
export const TEST_USER = "librarian";
export const TEST_PASSWORD = "e2e-only-not-a-secret";
```

The identity exists only inside the throwaway cluster: the API's end-to-end values file sets it. A real environment's smoke run signs nobody in.

### `e2e/support/fixtures.ts`

```ts
// e2e/support/fixtures.ts: what every browser test gets.
// - traceId: a W3C traceparent on every request to the product, printed on failure;
// - in the smoke selection, every request that could change data is refused
//   before it is sent (and listed as a "refused-request" annotation);
// - api: the product's public API, bound to the run's own API address, for
//   seeding and for removing exactly what the test created;
// - runTag: a name unique to this run, browser and test, for test data;
// - checkpoint: the accessibility scan.
import { test as base, expect, request, type APIRequestContext } from "@playwright/test";
import { randomBytes } from "node:crypto";
import { resolveRunTarget } from "./run-target";
import { scan } from "./axe";
import { AUTH_FILE } from "./identity";


type OwnApi = {
  get(path: string): Promise<unknown>;
  post(path: string, body: unknown): Promise<unknown>;
  remove(path: string): Promise<void>;
};

type Fixtures = {
  traceId: string;
  runTag: string;
  api: OwnApi;
  cleanup: (path: string) => void;
  checkpoint: (name: string) => Promise<void>;
};

const target = resolveRunTarget();

export const test = base.extend<Fixtures>({
  traceId: [
    async ({ context }, use, testInfo) => {
      const traceId = randomBytes(16).toString("hex");
      const refused: string[] = [];
      // The product's API gets the trace header. In the smoke selection every
      // request gets it, and every request that could change data is refused.
      const readOnly = (process.env.E2E_SELECTION ?? "journeys") === "smoke";
      const traced = (url: URL) => readOnly || url.origin === target.endpoints.api;
      await context.route("**/*", async (route) => {
        const req = route.request();
        if (readOnly && !["GET", "HEAD"].includes(req.method())) {
          refused.push(`${req.method()} ${new URL(req.url()).pathname}`);
          return route.abort("accessdenied"); // never sent
        }
        if (!traced(new URL(req.url()))) return route.continue();
        const headers = { ...req.headers(), traceparent: `00-${traceId}-${randomBytes(8).toString("hex")}-01` };
        return route.continue({ headers });
      });
      testInfo.annotations.push({ type: "trace-id", description: traceId });
      await use(traceId);
      for (const r of refused) testInfo.annotations.push({ type: "refused-request", description: r });
      if (testInfo.status !== testInfo.expectedStatus) console.log(`trace_id=${traceId} test="${testInfo.title}" retry=${testInfo.retry}`);
    },
    { auto: true },
  ],
  runTag: async ({}, use, testInfo) => {
    await use(`e2e-${target.runId.slice(-8)}-${testInfo.project.name}-${randomBytes(3).toString("hex")}`);
  },
  api: async ({}, use) => {
    const origin = target.endpoints.api;
    if (!origin) throw new Error("REFUSED: the run marker has no api endpoint; seeding needs the run's own API");
    const ctx: APIRequestContext = await request.newContext({ baseURL: origin, storageState: AUTH_FILE });
    const token = (await (await ctx.post("/api/session/refresh")).json()).accessToken as string;
    const call = async (method: string, path: string, data?: unknown) => {
      if (!path.startsWith("/") || path.startsWith("//")) throw new Error(`REFUSED: ${path} is not a path on the run's API`);
      const res = await ctx.fetch(path, { method, data, headers: { Authorization: `Bearer ${token}` }, maxRedirects: 0 });
      if (!res.ok()) throw new Error(`${method} ${path}: ${res.status()}`);
      return res.status() === 204 ? undefined : res.json();
    };
    await use({ get: (p) => call("GET", p), post: (p, b) => call("POST", p, b), remove: async (p) => void (await call("DELETE", p)) });
    await ctx.dispose();
  },
  cleanup: async ({ api }, use) => {
    const created: string[] = [];
    await use((path) => created.push(path));
    const errors: string[] = [];
    for (const path of created.reverse()) await api.remove(path).catch((e: Error) => errors.push(e.message));
    expect(errors, "removing what the test created").toEqual([]);
  },
  checkpoint: async ({ page }, use, testInfo) => {
    await use((name) => scan(page, testInfo, name));
  },
});

export { expect };
```

| Fixture | Does | Seen in the lab |
|---|---|---|
| `traceId` (automatic) | Adds a W3C `traceparent` to every request to the run's API and prints `trace_id=` when a test fails; annotates the test so the report and the checker can find it | The API's log held the id the failed test printed |
| Smoke: refuses writes | Aborts every request that is not GET or HEAD before it is sent and lists it as `refused-request` | The shell's session refresh (`POST /api/session/refresh`) was refused; the page still worked signed out |
| `api` | The public API at the run's own address only; a full URL or `//` is refused | |
| `cleanup` | Deletes exactly what the test registered, newest first, and fails the test on an error | Each browser removed its own loans |
| `runTag` | A name unique to run, browser and test, used in every record the test creates | Chromium, Firefox and WebKit ran at once without seeing each other's rows |
| `checkpoint` | The accessibility scan (`./axe-helper.md`) | |

### `e2e/auth.setup.ts`

```ts
// e2e/auth.setup.ts: one real sign-in for the whole run. The app keeps its
// access token in memory, which storageState cannot save; what is saved is the
// refresh cookie, and each page gets a fresh token from it on load.
import { test as setup, expect } from "@playwright/test";
import { AUTH_FILE, TEST_USER, TEST_PASSWORD } from "./support/identity";

setup("sign in once and keep the refresh cookie", async ({ page, context }) => {
  await page.goto("/sign-in");
  await page.getByLabel("Username").fill(TEST_USER);
  await page.getByLabel("Password").fill(TEST_PASSWORD);
  await page.getByRole("button", { name: "Sign in" }).click();
  await expect(page.getByRole("heading", { name: "Puzzle library" })).toBeVisible();
  const cookies = await context.cookies();
  expect(cookies.map((c) => c.name), "the refresh cookie").toContain("refresh");
  await context.storageState({ path: AUTH_FILE });
});
```

No scan runs in the setup project, so `getByLabel` is safe here (a password field has no role to find it by).

One real sign-in for the whole run, in a `setup` project the browser projects depend on (a project dependency gets fixtures, a trace and a report entry; `globalSetup` has no `page`). The app keeps its access token in memory, which `storageState` cannot save (it holds cookies, localStorage and, on request, IndexedDB; not sessionStorage, not memory). What is saved is the refresh cookie; each page asks for a fresh token with it on load. The same file serves Firefox and WebKit.
