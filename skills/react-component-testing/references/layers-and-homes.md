# Layers and Homes: What Gets Which Test

Self-contained. Use when deciding where a test lives and what kind it is: hooks, stores, route guards, the React integration layer, the shell-to-remote contract layer, and what this skill does not own. `test-pyramid` assigns the unit, integration and contract layers of a React app to this skill (W3-D16); journeys belong to `react-e2e-testing`.

## Before writing tests: risk and shape

1. List the units from the `ui-component-spec` and the code: components, hooks, stores, guards, pure functions.
2. Rate each by risk (what breaks for a user if it is wrong) and complexity (branches, states). Every unit is still tested to 100% lines and branches; the rating decides where extra cases go (more boundaries, more states).
3. Logic that is complex and tangled into a view (a component computing prices inside JSX) is moved out into a plain function or hook first and tested there; the component keeps a thin shell (Khorikov's Humble Object). Do not chase it through the rendered output.

## Homes

| Unit | How | File |
|---|---|---|
| Pure function | Plain Vitest test, every boundary | `x.test.ts` beside `x.ts` |
| Custom hook | `renderHook(() => useX(...), { initialProps })`, `rerender`, `act` for timers or outside updates; assert `result.current` | beside the hook |
| Store (an external store, Zustand-like or `useSyncExternalStore`) | The store's public API, plus one subscriber through `renderHook`; unsubscribe stops notifications | beside the store |
| Route guard | One test per session: signed out, signed in without the role, allowed; assert what is shown and that protected content is absent | beside the guard |
| Error boundary | A child that throws; assert the fallback and the reported error (through the telemetry edge) | beside the boundary |
| Component | Every state, interaction and validation boundary, plus axe | beside the component |
| React integration | The component with the real API client, a real `QueryClient` and MSW: requests sent, responses shown, errors mapped | beside the component |
| Shell-to-remote contract | Below | `src/contract/` |

The `tdd-gate` hook accepts `<name>.test.ts(x)` or `<name>.spec.ts(x)` (or a variant such as `<name>.a11y.test.tsx`) beside the file or in a `__tests__/` folder next to it. It is a **presence check**: before a `.ts`/`.tsx` implementation file is written or edited, a matching test file holding at least one `it`/`test` case must exist. It compares no dates and judges no assertions, so seeing the test fail first is still the author's job. Test support (`src/test/`, `__mocks__`, `__fixtures__`), tool configuration, `.d.ts`, entry and thin index files are exempt.

Keep Playwright specs out of Vitest: Vitest's default `include` picks up `*.spec.ts` anywhere (seen in the lab), so the config sets `include` to `src/**/*.test.{ts,tsx}` and excludes `e2e/**`.

## The shell-to-remote contract test

`microfrontend-architecture` requires every remote to be tested against the shell's actual exposed context before its independent deploy. This is that test. It is not a journey: no browser, no composition.

- The shell publishes its contract as a versioned package: the context type, the events it accepts, and a factory that builds a valid context for tests (`createShellContext(overrides)`).
- Each remote's `src/contract/shell-context.contract.test.tsx` renders the remote's exposed root component inside the provider built by that factory, at the version the remote declares, and asserts: it mounts; it reads the user and permissions from the context; each event it emits matches the shell's event type and carries the documented payload; a permission the context denies hides the action.
- The shell's own suite tests that it provides a context that satisfies the same type and handles each documented event.
- A breaking change to the contract is a new major version of the package; the type check fails first.

Not run in the lab (it has no shell): this layer's mechanics are unverified until a product with remotes runs it.

## What this skill does not own

| Need | Owner |
|---|---|
| Anything in `./what-jsdom-cannot-test.md` | `react-e2e-testing` |
| Journeys across pages or remotes, real sign-in | `react-e2e-testing` |
| The API description and its diff check | `api-contract-design`, `ci-pipeline` |
| Pact for service-to-service calls (never browser-to-API) | `go-contract-test`, `python-contract-test` |
| Test data rules | `test-fixture-design` |
| Doubles across stacks | `mock-generation` |

## Node

Node 22 is pinned in `.nvmrc` and in `package.json` `engines` (product owner, 2026-11-29). Vitest 5.1.2 and MSW 3.0.8 need Node 22.12 or later; StrykerJS 10.1.1 needs 22.0 or later. Node 22 is in maintenance until 2027-04-30; Node 26 is the active LTS. Moving to 26 is a later decision (the lab's 38 component tests also passed on Node 26.13.1; StrykerJS was not run there). A product image or pipeline on Node 20 (ended 2026-04-30) is out of line with this pin.
