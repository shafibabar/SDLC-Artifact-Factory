# The Mock Boundary and MSW 3

Self-contained. Use when a component test needs something faked, when writing MSW handlers, or when a test hits a request no handler answers. Versions: MSW 3.0.8, Vitest 5.1.2 with jsdom, TanStack Query 5.108.4. "Seen" means run in the lab on 2026-11-29.

## What may be faked (decision W3-D28)

A component test runs the app's own code: its components, hooks, API client, stores and query cache. Only **outside edges** are replaced (Khorikov's classical school: fake unmanaged dependencies, keep your own collaborators real):

| Edge | How | Never |
|---|---|---|
| The network | MSW handlers at the HTTP level, typed with the generated API types | `vi.mock` of the API client or a data hook |
| The clock | Vitest fake timers (`./timers-act-and-async.md`), or a clock passed in | Patching the app's own date helper |
| Telemetry | A recording telemetry object given through the app's provider; the test reads what was sent | Spying on the app's module that calls it |
| Browser features jsdom lacks (`IntersectionObserver`, `ResizeObserver`, `matchMedia`, `scrollTo`) | A small stand-in in `src/test/`, installed in the setup file | Faking the component that uses them; anything that needs real layout goes to e2e |
| The shell's context, for a remote | The shell's exposed context type, built by a factory in `src/test/` | A hand-written shape that can drift |

A mocked own hook or client module makes the test unable to fail for a wrong call: a component calling the hook correctly and one calling it wrongly both pass. `mock-generation` owns doubles across stacks and says the same for React.

## Handlers typed from the generated API types (decision W3-D22)

```ts
type GamePage = components["schemas"]["GamePage"];
export const API = "http://localhost:3000/api/v1"; // from the API description's servers entry

http.get<never, never, GamePage>(`${API}/games`, () =>
  HttpResponse.json(aGamePage([aGame({ name: "Carcassonne" })])),
);
```

- The three generics are path parameters, request body and response body. With the response typed, a handler returning a field the contract does not have, or missing one, fails the type check (`npm run typecheck` covers test files).
- Use the contract's real shapes: a cursor-paginated list returns `{ items, nextCursor }`; never an invented `page` number.
- Factories in `src/test/factories.ts` build typed objects with fresh ids; no shared mutable fixture (`test-fixture-design`).
- **Spell the base URL in the test support, from the API description; do not import the app's constant.** Seen: with handlers importing the app's base URL, a mutant that emptied it survived, because the handler moved with it.
- Relative paths work: under Vitest's jsdom `location` is `http://localhost:3000/`, and a relative `fetch("/api/v1/x")` matched a relative handler (seen). Absolute URLs from one constant are still clearer.

## One state per test: `server.use`

The default handlers are the happy path. A test that needs another state overrides one handler; the setup file resets them after each test.

| State | Handler body |
|---|---|
| Loading, held for the whole test | `await delay("infinite"); return HttpResponse.json(...)` (seen: held, and the run did not hang) |
| Empty | `HttpResponse.json(aGamePage([]))` |
| Server error | `problem(500, "Server error")`, a typed problem response |
| Permission denied | `problem(403, "Forbidden")`; the component shows its own permission message |
| Network failure | `HttpResponse.error()` |
| Next page | Read `new URL(request.url).searchParams.get("cursor")` |

Under Node, `delay()` with no argument or `"real"` waits a fixed 5 ms, so it does not hold a loading state; use `"infinite"`.

**A fresh `QueryClient` per test, with retries off.** TanStack Query retries a failed query three times with backoff by default, so an error-state test waits for seconds or times out, and a shared client leaks cached data between tests. The render helper builds one per render.

## Unhandled requests must fail the test

Seen with MSW 3.0.8:

| Setting | What happened to an unhandled request | Test |
|---|---|---|
| `onUnhandledRequest: "error"` (the MSW 2 key) | Ignored: a warning was printed and the request went out to the network | Passed |
| `onUnhandledFrame: ({ defaults }) => defaults.error()` | An error was printed; the request still went out | Passed |
| `onUnhandledFrame` callback that throws | The request got a **500 response** | Passes if the component shows an error state |
| The template's callback (record, throw) plus the setup file's `afterEach` check | 500 response, then the `afterEach` threw "Requests with no MSW handler: GET …" | **Failed** |

The type checker rejects `onUnhandledRequest` ("does not exist in type …SharedOptions"), so `npm run typecheck` over test support catches it too. `onUnhandledFrame: "error"` also only errors the request.

## Browser-to-API contracts: no Pact

Calls from the browser to the product's own API are not covered by Pact (product owner, 2026-11-29). The handlers use the types generated from the same API description, and the API-diff check in `api-contract-design` and `ci-pipeline` stops a breaking change to that description. Pact stays for service-to-service calls (`go-contract-test`, `python-contract-test`).
