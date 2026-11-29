# Test Support: Setup, Server, Handlers, Render, axe

Self-contained. Copy into `src/test/` when setting up component tests. This folder is test support: approved once as a class (product owner, 2026-11-27), left out of coverage and mutation and listed in every report. Shipped code never imports it (the coverage checker fails if it does). Each file is the one the lab ran on 2026-11-29; `generated.ts` there was a hand-written stand-in for the file `react-api-client` generates.

The setup file does what Testing Library cannot do while Vitest `globals` is off: cleanup after each test and React's act flag. It also makes any request without a handler fail the test (MSW 3 ignores `onUnhandledRequest`; a throwing `onUnhandledFrame` alone only turns the request into a 500).

### `src/test/setup.ts`

```ts
import "@testing-library/jest-dom/vitest";
import { cleanup } from "@testing-library/react";
import { toHaveNoViolations } from "jest-axe";
import { afterAll, afterEach, beforeAll, expect } from "vitest";
import { server, startServer, unhandled } from "./server";

expect.extend(toHaveNoViolations);

// globals are off, so Testing Library cannot register these itself.
(globalThis as { IS_REACT_ACT_ENVIRONMENT?: boolean }).IS_REACT_ACT_ENVIRONMENT = true;

beforeAll(() => startServer());
afterEach(() => {
  cleanup();
  server.resetHandlers();
  const missed = unhandled.splice(0);
  if (missed.length > 0) {
    throw new Error(`Requests with no MSW handler: ${missed.join(", ")}`);
  }
});
afterAll(() => server.close());
```

### `src/test/server.ts`

```ts
import { setupServer } from "msw/node";
import { handlers } from "./handlers";

export const server = setupServer(...handlers);

/** Requests no handler answered during the current test; the setup file fails the test if any remain. */
export const unhandled: string[] = [];

export function startServer() {
  server.listen({
    // MSW 3 reads only onUnhandledFrame; the old onUnhandledRequest key is ignored.
    onUnhandledFrame({ frame }) {
      const request = (frame.data as { request?: Request }).request;
      const what = request ? `${request.method} ${request.url}` : "a non-HTTP frame";
      unhandled.push(what);
      // Throwing errors the request. defaults.error() would only print.
      throw new Error(`No MSW handler for ${what}`);
    },
  });
}
```

Handlers are typed with the generated API types, spell the base URL from the API description (not imported from the app) and return the contract's real shapes (`nextCursor`, problem responses). One happy path each; a test overrides one with `server.use`.

### `src/test/handlers.ts`

```ts
import { http, HttpResponse } from "msw";
import type { components } from "../api/generated";
import { aGame, aGamePage } from "./factories";

type GamePage = components["schemas"]["GamePage"];
type Problem = components["schemas"]["Problem"];
type ReservationRequest = components["schemas"]["ReservationRequest"];
type Reservation = components["schemas"]["Reservation"];

/** The base URL from the API description's `servers` entry, spelled here rather than imported
 * from the app, so a wrong base URL in the app finds no handler and fails the test. */
export const API = "http://localhost:3000/api/v1";

/** Default handlers: the happy path. A test overrides one with server.use(...) for its own state. */
export const handlers = [
  http.get<never, never, GamePage>(`${API}/games`, () =>
    HttpResponse.json(aGamePage([aGame({ name: "Carcassonne" }), aGame({ name: "Azul", available: false })])),
  ),
  http.post<never, ReservationRequest, Reservation | Problem>(`${API}/reservations`, async ({ request }) => {
    if (request.headers.get("content-type") !== "application/json") {
      return HttpResponse.json({ type: "about:blank", title: "Unsupported media type", status: 415 }, { status: 415 });
    }
    const body = await request.json();
    return HttpResponse.json({ id: "res-1", gameId: body.gameId, days: body.days }, { status: 201 });
  }),
];

export function problem(status: number, title: string) {
  return HttpResponse.json<Problem>({ type: "about:blank", title, status }, { status });
}
```

### `src/test/factories.ts`

```ts
import type { components } from "../api/generated";

type Game = components["schemas"]["Game"];
type GamePage = components["schemas"]["GamePage"];

let next = 1;

export function aGame(overrides: Partial<Game> = {}): Game {
  const id = `game-${next++}`;
  return { id, name: `Game ${id}`, available: true, ...overrides };
}

export function aGamePage(items: Game[], nextCursor: string | null = null): GamePage {
  return { items, nextCursor };
}
```

The render helper builds a fresh `QueryClient` per test with retries off, gives telemetry through the app's own provider (an outside edge the test can read), and sets up user-event before rendering. Pass `advanceTimers` when the test uses fake timers.

### `src/test/render.tsx`

```tsx
import { QueryClient, QueryClientProvider } from "@tanstack/react-query";
import { render, type RenderOptions } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import type { ReactElement, ReactNode } from "react";
import { TelemetryProvider, type Telemetry } from "../telemetry/telemetry";

export type RecordedEvent = { event: string; attributes?: Record<string, string> };

/** Telemetry is an outside edge: tests read what was sent, never mock our own modules. */
export function recordingTelemetry(): Telemetry & { events: RecordedEvent[] } {
  const events: RecordedEvent[] = [];
  return { events, track: (event, attributes) => void events.push({ event, attributes }) };
}

type Options = Omit<RenderOptions, "wrapper"> & {
  telemetry?: Telemetry;
  advanceTimers?: (ms: number) => unknown;
};

/** A fresh QueryClient per test, retries off, so error states show at once and no cache leaks. */
export function renderWithProviders(ui: ReactElement, options: Options = {}) {
  const { telemetry = recordingTelemetry(), advanceTimers, ...rest } = options;
  const client = new QueryClient({
    defaultOptions: { queries: { retry: false, gcTime: Infinity }, mutations: { retry: false } },
  });
  function Wrapper({ children }: { children: ReactNode }) {
    return (
      <QueryClientProvider client={client}>
        <TelemetryProvider value={telemetry}>{children}</TelemetryProvider>
      </QueryClientProvider>
    );
  }
  const user = userEvent.setup(advanceTimers ? { advanceTimers } : {});
  return { user, client, telemetry, ...render(ui, { wrapper: Wrapper, ...rest }) };
}
```

The axe helper: WCAG 2.0, 2.1 and 2.2 A and AA tags, with the rules jsdom cannot measure switched off in the same call (tags alone switch them back on).

### `src/test/axe.ts`

```ts
import { axe } from "jest-axe";

/** WCAG 2.0, 2.1 and 2.2 level A and AA rules. Tags are not cumulative: every level is listed. */
export const WCAG_TAGS = ["wcag2a", "wcag2aa", "wcag21a", "wcag21aa", "wcag22aa"];

/**
 * Rules jsdom cannot measure (no layout, no computed colours). runOnly tags would switch them
 * back on, so they are switched off in the same call; the real-browser scan in
 * react-e2e-testing checks them.
 */
export const BROWSER_ONLY_RULES = ["color-contrast", "color-contrast-enhanced", "link-in-text-block", "target-size"];

export function checkA11y(container: Element) {
  return axe(container, {
    runOnly: { type: "tag", values: WCAG_TAGS },
    rules: Object.fromEntries(BROWSER_ONLY_RULES.map((id) => [id, { enabled: false }])),
  });
}
```

jest-axe ships no types; these two declaration files cover what the tests use.

### `src/test/jest-axe.d.ts`

```ts
// jest-axe ships no types; this declares the part the tests use.
declare module "jest-axe" {
  import type { AxeResults, RunOptions } from "axe-core";
  export function axe(html: Element | string, options?: RunOptions): Promise<AxeResults>;
  export const toHaveNoViolations: {
    toHaveNoViolations(results: AxeResults): { pass: boolean; message(): string };
  };
}
```

### `src/test/matchers.d.ts`

```ts
import "vitest";

declare module "vitest" {
  interface Matchers<T = any> {
    toHaveNoViolations(): T;
  }
}
```
