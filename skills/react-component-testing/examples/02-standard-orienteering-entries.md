# Example 2 (standard): Orienteering Club Event Entries

Self-contained. Read when a component has many states, an optimistic update that can roll back, a dialog that must hold focus, or when an exclusion is proposed. This example applies the rules and the lab's tool facts; its code was not run and its counts are illustrative (the lab is example 1).

## Input

One React app for an orienteering club. Members enter events and pick a course. The `ui-component-spec` for `EntryTable` lists: loading, empty ("No events open for entry"), error, permission-denied (a lapsed membership gets 403), populated; withdrawing an entry updates the row at once and restores it if the server refuses; a "Change course" dialog traps focus and returns it. The API lists entries by cursor. A date-picker library is used for the event filter. Standard profile: same rules as lean and enterprise.

## Output

**Which test, where** (`../references/layers-and-homes.md`):

| Unit | Test |
|---|---|
| `courseFee(course, member)` | Pure function: every age band boundary, both sides |
| `useEntries` (TanStack Query, cursor) | Through `EntryTable` with MSW; no separate mock of the hook |
| `EntryTable` | Five states, each with axe; "Show more" follows `nextCursor` |
| Withdraw (optimistic) | Two tests, below |
| `ChangeCourseDialog` | Focus in on open, Tab cycles inside, Escape closes, focus returns to "Change course" |
| `RequireMembership` guard | Signed out, lapsed, current |

**The optimistic withdraw, both outcomes.** Typed overrides, no mock of the mutation hook:

```tsx
it("removes the entry at once and keeps it removed when the server agrees", async () => {
  server.use(http.delete<{ id: string }, never, never>(`${API}/entries/:id`, () => new HttpResponse(null, { status: 204 })));
  const { user } = renderWithProviders(<EntryTable />);
  const row = await screen.findByRole("row", { name: /Night sprint/ });
  await user.click(within(row).getByRole("button", { name: "Withdraw" }));
  expect(screen.queryByRole("row", { name: /Night sprint/ })).not.toBeInTheDocument();
});

it("puts the entry back and says why when the server refuses", async () => {
  server.use(http.delete(`${API}/entries/:id`, () => problem(409, "Entries closed")));
  const { user } = renderWithProviders(<EntryTable />);
  const row = await screen.findByRole("row", { name: /Night sprint/ });
  await user.click(within(row).getByRole("button", { name: "Withdraw" }));
  expect(await screen.findByRole("alert")).toHaveTextContent("Entries for this event have closed");
  expect(screen.getByRole("row", { name: /Night sprint/ })).toBeInTheDocument();
});
```

The render helper's fresh `QueryClient` has retries off, so the 409 shows at once instead of after three retries.

**The date picker.** It opens a popover positioned by measuring the input. jsdom has no layout, so the popover's position is not tested here; the test types a date into the labelled field (`getByRole("textbox", { name: "From" })`) and asserts the filtered rows. The popover's placement and the picker's keyboard grid go to `react-e2e-testing`.

**The dialog's tests.** axe on the open dialog (WCAG A and AA tags, colour and target size off); `user.tab()` three times returns to the first control; `user.keyboard("{Escape}")` closes it and `expect(screen.getByRole("button", { name: "Change course" })).toHaveFocus()`.

**Coverage.** The first run printed:

```text
  src/components/EntryTable.tsx: lines 61/61; branches 21/22 (not taken: line 48 arm 2)
Line coverage: 312/312 lines
Branch coverage: 140/141 branches
Verdict: WAIVER-NEEDED
```

Line 48 is the `default:` of a `switch` over the API's entry status, which the generated type says cannot happen. Two choices were put to the product owner: test it with a handler returning an unknown status (the API might add one), or list the line. They chose the test, because the API-diff check allows new enum values only by approved exception. No waiver was used.

**A proposed exclusion.** `src/vendor/legacy-print.ts`, a copied print helper that only runs `window.print()`: the agent proposed `src/vendor/legacy-print.ts | file | pending | Calls window.print only; checked in the browser journey`. While pending, the checker stays INVALID; the product owner approved it, and the reports list it.

**Mutation before the release.** 486 planted; after triage, 481 killed and 5 recorded (each the value of a query key in a client with one query of that kind, or a log message no one reads). PASS 486/486; StrykerJS's score was 99.0%. The release workflow's publish job waited for it.

**Reports for approval:** coverage PASS (one approved exclusion listed), mutation PASS (five recorded mutants listed with reasons).
