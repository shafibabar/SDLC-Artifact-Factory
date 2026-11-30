# Test Skeletons: Component, Form, Hook, Store, Guard, Client

Self-contained. Copy the one that fits, rename, and replace the lab's names and expectations with the spec's. Each file passed in the lab on 2026-11-29 and, together, reached 100% lines and branches and killed every mutant except the three recorded ones. Write the test first and see it fail for the expected reason before writing the code.

## A data component: every state, typed overrides, axe on each

### `src/components/GameList.test.tsx`

```tsx
import { screen, within } from "@testing-library/react";
import { delay, http, HttpResponse } from "msw";
import { describe, expect, it } from "vitest";
import type { components } from "../api/generated";
import { checkA11y } from "../test/axe";
import { aGame, aGamePage } from "../test/factories";
import { API, problem } from "../test/handlers";
import { renderWithProviders } from "../test/render";
import { server } from "../test/server";
import { GameList } from "./GameList";

type GamePage = components["schemas"]["GamePage"];

describe("GameList", () => {
  it("shows loading while the request is held open", async () => {
    server.use(
      http.get<never, never, GamePage>(`${API}/games`, async () => {
        await delay("infinite");
        return HttpResponse.json(aGamePage([]));
      }),
    );
    const { container } = renderWithProviders(<GameList />);
    expect(screen.getByRole("status")).toHaveTextContent("Loading games…");
    expect(await checkA11y(container)).toHaveNoViolations();
  });

  it("lists each game with its availability", async () => {
    const { container } = renderWithProviders(<GameList />);
    const list = await screen.findByRole("list");
    const items = within(list).getAllByRole("listitem");
    expect(items.map((item) => item.textContent)).toEqual(["Carcassonne (available)", "Azul (on loan)"]);
    expect(screen.queryByRole("button", { name: "Show more games" })).not.toBeInTheDocument();
    expect(await checkA11y(container)).toHaveNoViolations();
  });

  it("follows the cursor when more games are requested", async () => {
    server.use(
      http.get<never, never, GamePage>(`${API}/games`, ({ request }) => {
        const cursor = new URL(request.url).searchParams.get("cursor");
        return cursor === "c2"
          ? HttpResponse.json(aGamePage([aGame({ name: "Dixit" })]))
          : HttpResponse.json(aGamePage([aGame({ name: "Catan" })], "c2"));
      }),
    );
    const { user } = renderWithProviders(<GameList />);
    await user.click(await screen.findByRole("button", { name: "Show more games" }));
    expect(await screen.findByText("Dixit (available)")).toBeInTheDocument();
    expect(screen.getByText("Catan (available)")).toBeInTheDocument();
    expect(screen.queryByRole("button", { name: "Show more games" })).not.toBeInTheDocument();
  });

  it("says so when there are no games", async () => {
    server.use(http.get<never, never, GamePage>(`${API}/games`, () => HttpResponse.json(aGamePage([]))));
    const { container } = renderWithProviders(<GameList />);
    expect(await screen.findByText("No games are listed yet.")).toBeInTheDocument();
    expect(await checkA11y(container)).toHaveNoViolations();
  });

  it("explains a refused request as a permission problem", async () => {
    server.use(http.get(`${API}/games`, () => problem(403, "Forbidden")));
    const { container } = renderWithProviders(<GameList />);
    expect(await screen.findByRole("alert")).toHaveTextContent("You do not have permission to see the game shelf.");
    expect(await checkA11y(container)).toHaveNoViolations();
  });

  it("shows a general error for a server failure", async () => {
    server.use(http.get(`${API}/games`, () => problem(500, "Server error")));
    const { container } = renderWithProviders(<GameList />);
    expect(await screen.findByRole("alert")).toHaveTextContent("The game list could not be loaded. Try again later.");
    expect(await checkA11y(container)).toHaveNoViolations();
  });

  it("shows a general error when the network fails", async () => {
    server.use(http.get(`${API}/games`, () => HttpResponse.error()));
    renderWithProviders(<GameList />);
    expect(await screen.findByRole("alert")).toHaveTextContent("could not be loaded");
  });
});
```

## A form: validation boundaries, disabled control, keyboard submit, telemetry edge

### `src/components/ReservationForm.test.tsx`

```tsx
import { createEvent, fireEvent, screen } from "@testing-library/react";
import { describe, expect, it, vi } from "vitest";
import { checkA11y } from "../test/axe";
import { recordingTelemetry, renderWithProviders } from "../test/render";
import { ReservationForm } from "./ReservationForm";

function setup(maxDays = 7) {
  const onReserve = vi.fn();
  const telemetry = recordingTelemetry();
  const view = renderWithProviders(<ReservationForm gameName="Azul" maxDays={maxDays} onReserve={onReserve} />, {
    telemetry,
  });
  return { ...view, onReserve, telemetry };
}

describe("ReservationForm", () => {
  it("reserves with the typed name and days when Enter is pressed", async () => {
    const { user, onReserve, telemetry } = setup();
    await user.type(screen.getByRole("textbox", { name: "Your name" }), "  Ada ");
    await user.clear(screen.getByRole("textbox", { name: "Days" }));
    await user.type(screen.getByRole("textbox", { name: "Days" }), "3{Enter}");
    expect(onReserve).toHaveBeenCalledWith({ borrower: "Ada", days: 3 });
    expect(telemetry.events).toEqual([{ event: "reservation.submitted", attributes: { days: "3" } }]);
    expect(screen.queryByRole("alert")).not.toBeInTheDocument();
  });

  it("reserves one day by default", async () => {
    const { user, onReserve } = setup();
    expect(screen.getByRole("form", { name: "Reserve Azul" })).toBeInTheDocument();
    await user.type(screen.getByRole("textbox", { name: "Your name" }), "Ada{Enter}");
    expect(onReserve).toHaveBeenCalledWith({ borrower: "Ada", days: 1 });
  });

  it("stops the browser's own form submission", async () => {
    const { user } = setup();
    await user.type(screen.getByRole("textbox", { name: "Your name" }), "Ada");
    // user-event cannot show whether the default action was prevented; a submit event can.
    const form = screen.getByRole("form", { name: "Reserve Azul" });
    const submit = createEvent.submit(form);
    fireEvent(form, submit);
    expect(submit.defaultPrevented).toBe(true);
  });

  it("keeps the button disabled until a name is typed, and a click on it does nothing", async () => {
    const { user, onReserve } = setup();
    const button = screen.getByRole("button", { name: "Reserve" });
    expect(button).toBeDisabled();
    await user.click(button); // user-event skips the click on a disabled button; it does not throw
    expect(onReserve).not.toHaveBeenCalled();
  });

  it("ignores Enter while the name is only spaces (the submit button is disabled)", async () => {
    const { user, onReserve } = setup();
    await user.type(screen.getByRole("textbox", { name: "Your name" }), "   {Enter}");
    expect(screen.getByRole("button", { name: "Reserve" })).toBeDisabled();
    expect(onReserve).not.toHaveBeenCalled();
  });

  it.each([
    ["0", "below one day"],
    ["8", "above the limit"],
    ["2.5", "not a whole number"],
  ])("rejects %s days (%s)", async (days) => {
    const { user, onReserve } = setup(7);
    await user.type(screen.getByRole("textbox", { name: "Your name" }), "Ada");
    await user.clear(screen.getByRole("textbox", { name: "Days" }));
    await user.type(screen.getByRole("textbox", { name: "Days" }), days);
    await user.click(screen.getByRole("button", { name: "Reserve" }));
    expect(screen.getByRole("alert")).toHaveTextContent("Choose between 1 and 7 days.");
    expect(onReserve).not.toHaveBeenCalled();
  });

  it("accepts exactly the limit", async () => {
    const { user, onReserve } = setup(7);
    await user.type(screen.getByRole("textbox", { name: "Your name" }), "Ada");
    await user.clear(screen.getByRole("textbox", { name: "Days" }));
    await user.type(screen.getByRole("textbox", { name: "Days" }), "7");
    await user.click(screen.getByRole("button", { name: "Reserve" }));
    expect(onReserve).toHaveBeenCalledWith({ borrower: "Ada", days: 7 });
  });

  it("clears an earlier error after a valid submit", async () => {
    const { user } = setup(7);
    await user.type(screen.getByRole("textbox", { name: "Your name" }), "Ada");
    await user.clear(screen.getByRole("textbox", { name: "Days" }));
    await user.type(screen.getByRole("textbox", { name: "Days" }), "9{Enter}");
    expect(screen.getByRole("alert")).toBeInTheDocument();
    await user.type(screen.getByRole("textbox", { name: "Days" }), "{Backspace}5{Enter}");
    expect(screen.queryByRole("alert")).not.toBeInTheDocument();
  });

  it("has no WCAG A or AA violations, empty and with an error", async () => {
    const { user, container } = setup();
    expect(await checkA11y(container)).toHaveNoViolations();
    await user.type(screen.getByRole("textbox", { name: "Your name" }), "Ada");
    await user.clear(screen.getByRole("textbox", { name: "Days" }));
    await user.type(screen.getByRole("textbox", { name: "Days" }), "0{Enter}");
    expect(screen.getByRole("alert")).toBeInTheDocument();
    expect(await checkA11y(container)).toHaveNoViolations();
  });
});
```

## A hook with time

Fake timers with `shouldAdvanceTime: true` (the default fake timers hang user-event and `findBy` under Vitest); exact time boundaries through `renderHook` and `act`.

### `src/hooks/useDebouncedValue.test.tsx`

```tsx
import { act, render, renderHook, screen } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { useState } from "react";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { useDebouncedValue } from "./useDebouncedValue";

function Search() {
  const [text, setText] = useState("");
  const debounced = useDebouncedValue(text, 300);
  return (
    <>
      <label htmlFor="q">Search</label>
      <input id="q" value={text} onChange={(e) => setText(e.target.value)} />
      <output aria-label="Searching for">{debounced}</output>
    </>
  );
}

describe("useDebouncedValue", () => {
  // shouldAdvanceTime: Testing Library advances only Jest's fake timers, so under Vitest's
  // default fake timers every user-event call and findBy* query waits for ever.
  beforeEach(() => vi.useFakeTimers({ shouldAdvanceTime: true }));
  afterEach(() => {
    vi.runOnlyPendingTimers();
    vi.useRealTimers();
  });

  it("keeps the old value until the delay has passed", () => {
    const { result, rerender } = renderHook(({ value }) => useDebouncedValue(value, 300), {
      initialProps: { value: "a" },
    });
    rerender({ value: "ab" });
    act(() => vi.advanceTimersByTime(299));
    expect(result.current).toBe("a");
    act(() => vi.advanceTimersByTime(1));
    expect(result.current).toBe("ab");
  });

  it("drops a pending value when a newer one arrives", () => {
    const { result, rerender } = renderHook(({ value }) => useDebouncedValue(value, 300), {
      initialProps: { value: "a" },
    });
    rerender({ value: "ab" });
    act(() => vi.advanceTimersByTime(100));
    rerender({ value: "abc" });
    act(() => vi.advanceTimersByTime(200));
    expect(result.current).toBe("a");
    act(() => vi.advanceTimersByTime(100));
    expect(result.current).toBe("abc");
  });

  it("shows the typed text once typing has paused", async () => {
    const user = userEvent.setup({ advanceTimers: vi.advanceTimersByTime });
    render(<Search />);
    await user.type(screen.getByRole("textbox", { name: "Search" }), "dixit");
    act(() => vi.advanceTimersByTime(300));
    expect(screen.getByRole("status", { name: "Searching for" })).toHaveTextContent("dixit");
  });
});
```

## A store

### `src/store/basketStore.test.tsx`

```tsx
import { act, renderHook } from "@testing-library/react";
import { describe, expect, it } from "vitest";
import { createBasketStore, useBasket } from "./basketStore";

describe("basket store", () => {
  it("adds a game once and refuses a duplicate", () => {
    const store = createBasketStore(2);
    expect(store.add("t1")).toBe(true);
    expect(store.add("t1")).toBe(false);
    expect(store.getSnapshot()).toEqual(["t1"]);
  });

  it("refuses a game beyond the limit", () => {
    const store = createBasketStore(1);
    store.add("t1");
    expect(store.add("t2")).toBe(false);
    expect(store.getSnapshot()).toEqual(["t1"]);
  });

  it("removes only the named game", () => {
    const store = createBasketStore(3);
    store.add("t1");
    store.add("t2");
    store.remove("t1");
    expect(store.getSnapshot()).toEqual(["t2"]);
  });

  it("stops telling a listener after it unsubscribes", () => {
    const store = createBasketStore(3);
    const heard: string[][] = [];
    const unsubscribe = store.subscribe(() => heard.push(store.getSnapshot()));
    store.add("t1");
    unsubscribe();
    store.add("t2");
    expect(heard).toEqual([["t1"]]);
  });

  it("re-renders a subscriber on add and remove, and stops after unmount", () => {
    const store = createBasketStore(3);
    const { result, unmount } = renderHook(() => useBasket(store));
    act(() => void store.add("t1"));
    expect(result.current).toEqual(["t1"]);
    act(() => store.remove("t1"));
    expect(result.current).toEqual([]);
    unmount();
    expect(() => store.add("t2")).not.toThrow();
  });
});
```

## A route guard

### `src/routes/RequireRole.test.tsx`

```tsx
import { render, screen } from "@testing-library/react";
import { describe, expect, it } from "vitest";
import { RequireRole } from "./RequireRole";

describe("RequireRole", () => {
  it("asks a signed-out visitor to sign in", () => {
    render(<RequireRole session={null} role="lender">secret</RequireRole>);
    expect(screen.getByRole("alert")).toHaveTextContent("Sign in to continue.");
    expect(screen.queryByText("secret")).not.toBeInTheDocument();
  });

  it("refuses a member without the role", () => {
    render(<RequireRole session={{ userId: "u1", roles: ["member"] }} role="lender">secret</RequireRole>);
    expect(screen.getByRole("alert")).toHaveTextContent("You do not have access to this page.");
    expect(screen.queryByText("secret")).not.toBeInTheDocument();
  });

  it("shows the page to a member with the role", () => {
    render(<RequireRole session={{ userId: "u1", roles: ["lender"] }} role="lender">secret</RequireRole>);
    expect(screen.getByText("secret")).toBeInTheDocument();
    expect(screen.queryByRole("alert")).not.toBeInTheDocument();
  });
});
```

## The API client (React integration through MSW)

### `src/api/client.test.ts`

```ts
import { http, HttpResponse } from "msw";
import { describe, expect, it } from "vitest";
import { server } from "../test/server";
import { API } from "../test/handlers";
import { ApiError, reserveGame } from "./client";

describe("reserveGame", () => {
  it("posts the request as JSON and returns the reservation", async () => {
    const result = await reserveGame({ gameId: "game-9", borrower: "Ada", days: 2 });
    expect(result).toEqual({ id: "res-1", gameId: "game-9", days: 2 });
  });

  it("turns a refused request into an ApiError with the status", async () => {
    server.use(http.post(`${API}/reservations`, () => new HttpResponse(null, { status: 409 })));
    await expect(reserveGame({ gameId: "game-9", borrower: "Ada", days: 2 })).rejects.toEqual(
      expect.objectContaining({ status: 409 }),
    );
    await expect(reserveGame({ gameId: "game-9", borrower: "Ada", days: 2 })).rejects.toBeInstanceOf(ApiError);
    await expect(reserveGame({ gameId: "game-9", borrower: "Ada", days: 2 })).rejects.toThrow("request failed with 409");
  });
});
```

## A pure function

### `src/api/pages.test.ts`

```ts
import { describe, expect, it } from "vitest";
import { lastPageSize, pageCount } from "./pages";

describe("pageCount", () => {
  it("counts a partly filled last page", () => {
    expect(pageCount(5, 2)).toBe(3);
  });
  it("counts no page for no items", () => {
    expect(pageCount(0, 2)).toBe(0);
  });
  it("treats a page size below one as one", () => {
    expect(pageCount(3, 0)).toBe(3);
  });
  it("counts huge totals in few steps", () => {
    expect(pageCount(2_000_000_000, 1_000_000_000)).toBe(2);
  });
});

describe("lastPageSize", () => {
  it("is the remainder when the last page is partly filled", () => {
    expect(lastPageSize(5, 2)).toBe(1);
  });
  it("is a full page when the total divides evenly", () => {
    expect(lastPageSize(4, 2)).toBe(2);
  });
});
```

## A provider's default

### `src/telemetry/telemetry.test.tsx`

```tsx
import { render, screen } from "@testing-library/react";
import { describe, expect, it } from "vitest";
import { useTelemetry } from "./telemetry";

function Probe() {
  const telemetry = useTelemetry();
  telemetry.track("probe");
  return <p>rendered</p>;
}

describe("useTelemetry", () => {
  it("falls back to a no-op outside a provider", () => {
    render(<Probe />);
    expect(screen.getByText("rendered")).toBeInTheDocument();
  });
});
```
