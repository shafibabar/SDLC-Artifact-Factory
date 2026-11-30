# Choosing and Writing Browser Journeys

Self-contained. Read when choosing which journeys to write, writing or fixing one, or reviewing one. Seen-in-the-lab facts are from 2026-11-30 (Playwright 1.65.1, Chromium, Firefox and WebKit builds of that version, macOS arm64).

## What belongs here

A journey proves what only the composed app in a real browser can: the shell loading a remote at runtime, navigation between parts the shell and different remotes own, sign-in and session, a remote that fails to load, layout, colour and target size (`./accessibility-scan.md`). Every state, permutation and validation boundary of one component is a component test (`react-component-testing`); repeating it here inverts the pyramid (`test-pyramid`).

- **One test per Must Have acceptance criterion that needs the composed app**, and its title starts with the criterion id: `AC-US-1.1 a member borrows a puzzle and sees it in My loans`. `bdd-feature-file` tags the scenarios with the same ids. `check-react-e2e-run.sh --must e2e/must-have.txt --features <dir>` fails the run (`UNCOVERED`) when a Must Have criterion has no passing browser test carrying its id. `must-have.txt` lists Must Have story ids (every criterion of the story then needs a browser test) or single criterion ids; a Must Have criterion the test strategy proves at a lower layer is not listed, and the strategy says where it is proven. Say "Must Have", never "P1".
- **The remote-failure journey**, for every remote: the shell says the part could not be loaded, offers to try again, and the rest of the shell still works.
- **A cross-part journey** for each flow that crosses parts: act in one remote, see the effect where the shell or another remote shows it.

## The shape of a journey

1. Enter through the shell (`page.goto("/")` with the guarded base URL), never a remote's own address: a remote outside the shell has no session or context.
2. Reach the remote through the shell's own link, so the real runtime load happens; a fresh `page.goto` to a deep path is a different journey.
3. Act through roles and names (`getByRole(role, { name })`); never `getByLabel` or `ariaSnapshot` in a file that scans (Firefox crash: `./accessibility-scan.md`); a test id only where nothing else exists, and then fix the markup.
4. After each step that shows a new state, assert what the user sees, then call `checkpoint("<name>")`.
5. For a result that appears later (a projection updated by a Domain Event), wait with a web-first assertion that re-reads the page: `await expect(row).toContainText(...)`, or reload inside `expect(async () => { await page.reload(); await expect(row).toBeVisible(); }).toPass({ timeout: 15_000 })`. Never `expect.poll` on the page and never `waitForTimeout`.

## Waiting: what goes wrong

| Instead of | Write | Why |
|---|---|---|
| `page.waitForTimeout(3000)` | `await expect(locator).toBeVisible()` | A fixed wait is flaky or slow |
| `expect.poll(() => locator.isVisible())` | `await expect(locator).toBeVisible()` | Web-first assertions already retry; polling a DOM value adds nothing and hides the message |
| `expect.poll` for data shown only after a reload | `toPass` around `reload` plus the assertion, with a timeout | A page does not refetch by itself; `toPass` has no default timeout |
| `expect.poll(fetch(...))` | Fine for a value that is not on the page (the API, through the `api` fixture) | |

## Forms

- A native `<select>`: `selectOption("south")` or `selectOption({ label: "Tea shop" })`. It waits for the options and fires `input` and `change`; clicking an `<option>` is not the documented way.
- Find inputs and selects by role and name: `getByRole("textbox", { name: "Borrower name" })`, `getByRole("combobox", { name: "Puzzle" })`. Not `getByLabel`: it matches labels **containing** the text (seen: it matched a form labelled "Borrow a puzzle" too), and in Playwright 1.65.1's Firefox it crashes the page after a scan.
- A select wrapped in its `<label>` gets the options' text in its accessible name (seen: "Puzzle Mountain lakeTea shop"), so a name match fails. Label it with `htmlFor` and an `id`; that is a fix to the product, found by the test.

## Sign-in

One real sign-in for the whole run, in the `setup` project, saved with `storageState` to `e2e/.auth/session.json` (git-ignored). `storageState` keeps cookies and localStorage (IndexedDB on request), never sessionStorage and never memory, so an access token held in memory is not saved; the saved refresh cookie is, and each page gets a new access token from it on load (`react-api-client`'s token standard). Never a sign-in through the UI in every test, never `globalSetup` with a `page` (it has none), never a production credential or a token minted by hand.

## Test data and isolation

- Every record a test creates carries the `runTag` (run, browser, random part) and is registered with `cleanup` at creation; assertions look only at the test's own rows.
- Each browser project creates its own data: Chromium, Firefox and WebKit ran together (`--workers=3`) on one API without seeing each other's rows.
- Assert the starting state before acting when it matters (an empty list for this tag).
- A test never depends on another test's data or order.

## Trace id on failure

The `traceId` fixture puts a W3C `traceparent` on every request to the run's API and prints `trace_id=<id> test="…" retry=<n>` when a test fails; it is also an annotation in the JSON report, and the checker fails a failed or flaky test without one (`NOTRACE`). Seen: the API's log held the printed id. Find the services' side of the failure with that id in the evidence (`e2e-evidence/logs/`) or the tracing backend.

## Workers and sharding

`workers: 1` is Playwright's CI guidance; a longer suite shards: `./e2e/run-react-e2e-suite.sh journeys --shard=1/2` in one job and `--shard=2/2` in another, each with its own results folder, and every shard's verdict must pass. Files run in parallel, tests in one file in order; `fullyParallel` is not needed for journeys.
