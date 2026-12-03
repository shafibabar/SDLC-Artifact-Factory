# Queries, Interactions and Assertions

Self-contained. Use when choosing how a component test finds an element, how it acts as the user, and what it asserts. Versions: `@testing-library/react` 16.3.3, `@testing-library/dom` 10.4.2, `@testing-library/user-event` 14.6.13, Vitest 5.1.2, jsdom 31.0.1. "Seen" means run in the lab on 2026-11-29.

## Which query

Queries are tried in this order because each step down proves less about what a user, including a screen-reader user, can find (Testing Library's priority; Roldán: a test id is a signal to fix the markup):

| Order | Query | A pass proves |
|---|---|---|
| 1 | `getByRole(role, { name })` | The element has that role and accessible name in the accessibility tree |
| 2 | `getByLabelText` | A form field has a programmatic label |
| 3 | `getByPlaceholderText`, `getByText`, `getByDisplayValue` | The content or current value is shown; nothing about a control's labelling |
| 4 | `getByAltText`, `getByTitle` | An image's text alternative; a title attribute |
| Last | `getByTestId` | Only that an attribute exists. Reaching for it is a finding: give the element a role and a name instead. Legitimate only for an element with no user-facing semantics |

**What a role query does not prove.** It proves role and name, not that the control works from a keyboard or announces its state. Seen: a `<div role="button">fake button</div>` passed `getByRole("button")` and every axe rule, yet has no keyboard handler. So a role query is not "proof of WCAG 4.1.2": keyboard use is asserted with user-event (`user.tab()`, `user.keyboard("{Enter}")`, `expect(...).toHaveFocus()`), and state with `toBeChecked`, `toBeDisabled`, `toHaveAttribute("aria-expanded", "true")`.

**Variants.**

| Variant | No match | One match | Several | Waits |
|---|---|---|---|---|
| `getBy` | throws | element | throws | no |
| `queryBy` | `null` | element | throws | no |
| `findBy` | rejects | element | rejects | yes (1000 ms default) |
| `getAllBy` / `queryAllBy` / `findAllBy` | throws / `[]` / rejects | array | array | `findAll` waits |

- Something that should be absent: `expect(screen.queryByRole("alert")).not.toBeInTheDocument()`.
- Something that appears after a request or timer: `await screen.findByRole(...)`. Never a fixed sleep, and never `waitFor` with an empty callback.
- Inside one region: `within(screen.getByRole("list")).getAllByRole("listitem")`.
- Use `screen`, not the render result's queries.

## How to interact

`const user = userEvent.setup()` before rendering (the render helper does it), then `await user.click / type / clear / keyboard / tab / selectOptions / hover`.

Seen in the lab (user-event 14.6.13):
- `user.type(input, "ab")` fired `pointerdown, mousedown, focus, click` **once**, then `keydown, keypress, input, keyup` **for each character**. Pointer and focus events do not repeat per character.
- `fireEvent.change(input, { target: { value: "Restricted" } })` fired one change: an `onKeyDown` Enter handler was never called. `user.type(input, "{Enter}")` called it.
- `user.click` on a `disabled` button **resolved without error** and called nothing. Assert `toBeDisabled()` and `expect(onClick).not.toHaveBeenCalled()`; do not expect a throw.
- `user.click` on an element with `pointer-events: none` **threw** ("Unable to perform pointer interaction"). jsdom has no layout, so a button covered by another element is not detected: that is a browser test.
- Enter in a field of a form whose only submit button is disabled did not submit (implicit submission follows the default button).
- `type` on a disabled field types nothing.

`fireEvent` is allowed only for what user-event has no method for. Example, seen: checking that a form stops the browser's own submission (the mutant removing `event.preventDefault()` survived every user-event test):

```tsx
const form = screen.getByRole("form", { name: "Reserve Azul" });
const submit = createEvent.submit(form);
fireEvent(form, submit);
expect(submit.defaultPrevented).toBe(true);
```

A `<form>` has the role `form` only when it has an accessible name (`aria-label` or `aria-labelledby`).

## What to assert

Assert what the user sees or what leaves the component (a callback's arguments, a request's body, a telemetry event), never internal state, hook return values inside a component, CSS classes or call counts on the app's own code. A refactor that keeps behaviour must keep the tests green (Khorikov's resistance to refactoring).

| Spec element | Test |
|---|---|
| Each state: loading, empty, error, permission-denied, populated | One test each, asserting the visible outcome, and axe on it |
| Each interaction | Through user-event; assert the outcome |
| Each validation rule | Both sides of every boundary (0, 1, the limit, limit + 1, a non-integer) |
| Each callback or request | Its exact arguments or body |

Assertions come from `@testing-library/jest-dom` (`toBeInTheDocument`, `toHaveTextContent`, `toBeDisabled`, `toHaveFocus`, `toHaveAccessibleName`), registered once in the setup file.

## Snapshots

A snapshot is right for a small, stable value whose whole shape matters and whose diff a reviewer can read at a glance (a resolved design-token object, a formatter's output). It is wrong for a rendered component: a long DOM diff tells the reviewer nothing about behaviour and gets accepted blindly.

Vitest facts (5.1.2, seen):
- `vitest -u` (or `--update`) rewrites changed snapshots and **deletes obsolete ones**. Never in CI.
- Locally, a new snapshot is written and an obsolete one is only reported ("1 obsolete", exit 0).
- With `CI=true`, a missing snapshot fails the test and an obsolete one fails the run (exit 1). GitHub Actions sets `CI` itself.
- `toMatchInlineSnapshot()` writes the value into the test file.

## Checks are not testing

These tests are checks: they confirm what someone specified (Crispin and Gregory). Exploratory and manual accessibility passes belong to `uat-plan`.
