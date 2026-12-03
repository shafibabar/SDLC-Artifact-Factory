# Timers, act and Waiting

Self-contained. Use when a test involves time (debounce, polling, timeouts), when React prints an act warning, or when a test hangs or times out. Versions: React 19.3.1, `@testing-library/react` 16.3.3, user-event 14.6.13, Vitest 5.1.2. "Seen" means run in the lab on 2026-11-29.

## The setup file does what Testing Library cannot do under Vitest

Testing Library registers its `afterEach(cleanup)` and sets React's `IS_REACT_ACT_ENVIRONMENT` only when `afterEach` and `beforeAll` are globals. Vitest's `globals` is off by default, so the setup file does both itself (see `../templates/test-support.md`). Without the flag React cannot check act at all; without cleanup, one test's DOM stays for the next.

## act warnings

React 19 prints "An update to X inside a test was not wrapped in act(...)" when state changes after the test stopped watching. Seen: a component that updated after a resolved promise printed the warning when the test asserted synchronously and moved on; awaiting the outcome (`await screen.findByText("done")`) removed it.

The fix is to wait for the visible outcome, not to wrap things in `act` by hand. `render`, user-event and `findBy` already use act. Call `act` yourself only around something you drive directly: `act(() => vi.advanceTimersByTime(300))`, or a store update made outside React in a hook test.

## Fake timers under Vitest

Seen, Vitest 5.1.2 with user-event 14.6.13:

| Setup | user-event call | `findBy` |
|---|---|---|
| `vi.useFakeTimers()` (default: fakes `setTimeout`, `Date`, `performance` and the rest) | **Hung** until the test timeout, with or without `advanceTimers` | **Hung** |
| `vi.useFakeTimers({ toFake: ["setTimeout", "clearTimeout"] })` + `advanceTimers` | **Hung** | not tried |
| `vi.useFakeTimers({ shouldAdvanceTime: true })` | Worked | Worked |
| `shouldAdvanceTime: true` + `userEvent.setup({ delay: 1000 })` without `advanceTimers` | Worked, but took 5.4 s of real time | |
| `shouldAdvanceTime: true` + `userEvent.setup({ delay: 1000, advanceTimers: vi.advanceTimersByTime })` | Worked in 24 ms | |

Why (from the libraries' source, consistent with what was seen): Testing Library detects only **Jest's** fake timers. Under Vitest it never advances them, and its async wrapper ends every user-event call and every wait with a `setTimeout(0)` that a fully faked clock never fires.

So, in a test that uses fake timers:

```ts
beforeEach(() => vi.useFakeTimers({ shouldAdvanceTime: true }));
afterEach(() => {
  vi.runOnlyPendingTimers();
  vi.useRealTimers();
});

it("shows the typed text once typing has paused", async () => {
  const user = userEvent.setup({ advanceTimers: vi.advanceTimersByTime });
  render(<Search />);
  await user.type(screen.getByRole("textbox", { name: "Search" }), "dixit");
  act(() => vi.advanceTimersByTime(300));
  expect(screen.getByRole("status", { name: "Searching for" })).toHaveTextContent("dixit");
});
```

- With `shouldAdvanceTime`, fake time also moves with real time (20 ms steps). For an exact boundary ("still the old value at 299 ms"), assert through `renderHook` and `act(() => vi.advanceTimersByTime(...))` with no awaits in between, as the hook skeleton in `../templates/test-skeletons.md` does.
- Run axe with real timers: axe-core does not work while timers are mocked (jest-axe's documentation). Switch to real timers before a scan in a fake-timer test.
- `vi.waitFor`, `vi.waitUntil` and `expect.poll` advance fake timers themselves; Testing Library's `waitFor` does not.

## Waiting for an outcome

- Appearance: `await screen.findByRole(...)` (default 1000 ms, polling every 50 ms).
- Disappearance: `await waitForElementToBeRemoved(() => screen.queryByRole("status"))`; it throws if the element is already gone.
- A request that must never resolve during the test: `delay("infinite")` in the handler (`./mock-boundary-and-msw.md`).
- Never a fixed sleep and never `waitFor(() => {})`: they pass or fail by timing, not by behaviour.
- An error-state test that times out usually means query retries: the render helper's fresh `QueryClient` has `retry: false`.
