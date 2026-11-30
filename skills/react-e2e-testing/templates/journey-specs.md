# Journey, Smoke and Screenshot Specs

Self-contained. Copy the shapes when writing the product's browser tests; the journeys themselves are the product's. Each file ran on 2026-11-30 in the lab of this skill (a puzzle library: a shell, a catalogue remote, an API) in the throwaway kind cluster. Read `../references/journeys-and-waiting.md` before writing a journey.

## Journeys: one per Must Have criterion that needs the composed app

The title starts with the criterion id (`AC-US-n.m`, from the feature files), so `check-react-e2e-run.sh` can find a passing test for every Must Have criterion and fail the run when one has none.

### `e2e/journeys/borrowing.spec.ts`

```ts
// e2e/journeys/borrowing.spec.ts: Must Have criteria of US-1 (borrowing).
// Each test title starts with the criterion it proves.
import { test, expect } from "../support/fixtures";

test("AC-US-1.1 a member borrows a puzzle in the catalogue and sees it in My loans", async ({ page, api, cleanup, runTag, checkpoint }) => {
  await page.goto("/");
  await page.getByRole("link", { name: "Catalogue" }).click(); // through the shell: the real remote load
  await expect(page.getByRole("heading", { name: "Catalogue" })).toBeVisible();
  await checkpoint("catalogue");

  // After a checkpoint, find controls by role and name, never getByLabel (Firefox crash, see the Gotchas).
  await page.getByRole("textbox", { name: "Borrower name" }).fill(runTag);
  await page.getByRole("combobox", { name: "Puzzle" }).selectOption({ label: "Tea shop" });
  await page.getByRole("combobox", { name: "Branch" }).selectOption("south");
  await page.getByRole("button", { name: "Borrow" }).click();
  await expect(page.getByRole("status")).toHaveText(`Borrowed for ${runTag}.`);
  const created = (await api.get(`/api/loans?borrower=${runTag}`)) as { items: { id: string }[] };
  for (const loan of created.items) cleanup(`/api/loans/${loan.id}`);
  expect(created.items).toHaveLength(1);

  await page.getByRole("link", { name: "My loans" }).click(); // a different part of the app, owned by the shell
  const row = page.getByRole("row").filter({ hasText: runTag });
  await expect(row).toContainText("Tea shop");
  await expect(row).toContainText("south");
  await checkpoint("my-loans");
});

test("AC-US-1.2 the catalogue pages through every puzzle", async ({ page, checkpoint }) => {
  await page.goto("/");
  await page.getByRole("link", { name: "Catalogue" }).click();
  await expect(page.getByRole("listitem").filter({ hasText: "Mountain lake" })).toBeVisible();
  await page.getByRole("button", { name: "Show more puzzles" }).click();
  await expect(page.getByRole("listitem").filter({ hasText: "Night sky" })).toBeVisible();
  await expect(page.getByRole("button", { name: "Show more puzzles" })).toHaveCount(0); // nextCursor was null
  await checkpoint("catalogue-all-pages");
});
```

What the shape proves: the journey enters through the shell, reaches the remote through the shell's own link (the real remote load), acts in the remote, and checks the effect in a part the shell owns. Controls are found by role and name (`getByRole("combobox", { name: "Puzzle" })`), never with `getByLabel` or `ariaSnapshot` in a file that scans: in Playwright 1.65.1's Firefox, `getByLabel` after a scan crashes the page (`../references/accessibility-scan.md`). A native `<select>` is set with `selectOption`. The data carries the run tag and is removed by the `cleanup` fixture, also when the test fails. Each step that shows a new state ends with an assertion of what the user sees, then the scan.

### `e2e/journeys/remote-failure.spec.ts`

```ts
// e2e/journeys/remote-failure.spec.ts: the shell when a remote cannot be loaded.
import { test, expect } from "../support/fixtures";

test("AC-US-2.1 when the catalogue cannot be loaded the shell says so and offers to try again", async ({ page, context, checkpoint }) => {
  // The one edge faked in a journey: the remote's entry fails to arrive.
  await context.route(/\/remoteEntry\.js$/, (route) => route.abort("connectionrefused"));
  await page.goto("/");
  await page.getByRole("link", { name: "Catalogue" }).click();
  const alert = page.getByRole("alert");
  await expect(alert).toContainText("The catalogue could not be loaded.");
  await expect(alert.getByRole("button", { name: "Try again" })).toBeVisible();
  await expect(page.getByRole("link", { name: "My loans" })).toBeVisible(); // the shell still works
  await checkpoint("catalogue-unavailable");
});
```

The one edge a journey fakes: the remote's entry fails to arrive (`route.abort`), as a lost deployment or a network fault would make it. The product's own API is never faked in a journey; a test that needs a canned response is a component test (`react-component-testing`).

### `e2e/must-have.txt`

```text
# Must Have stories (from ideate/moscow.md); each of their criteria needs a passing browser test
US-1
US-2
```

## Read-only smoke

### `e2e/smoke/shell.smoke.spec.ts`

```ts
// e2e/smoke/shell.smoke.spec.ts: read-only. Safe against a deployed environment:
// the fixtures refuse every request that could change data.
import { test, expect } from "../support/fixtures";

test("smoke: the shell loads and the catalogue remote shows puzzles", async ({ page, checkpoint }) => {
  await page.goto("/");
  await expect(page.getByRole("heading", { name: "Puzzle library" })).toBeVisible();
  await page.getByRole("link", { name: "Catalogue" }).click();
  await expect(page.getByRole("heading", { name: "Catalogue" })).toBeVisible();
  await expect(page.getByRole("listitem").first()).toBeVisible();
  await checkpoint("smoke-catalogue");
});
```

Runs inside every run (`./e2e/run-react-e2e-suite.sh smoke`) and, after a promotion, against the deployed address (`E2E_SMOKE_URL=https://… ./e2e/run-react-e2e-suite.sh smoke`). It needs no data of its own and signs nobody in.

## Screenshot comparison: named pages only

### `e2e/visual/catalogue.visual.spec.ts`

```ts
// e2e/visual/catalogue.visual.spec.ts: a named page compared with its approved image.
// Fixed data only: the catalogue's puzzles are seeded, nothing the run creates is shown.
import { test, expect } from "../support/fixtures";

test("visual: the catalogue page matches its approved image", async ({ page }) => {
  await page.goto("/");
  await page.getByRole("link", { name: "Catalogue" }).click();
  await expect(page.getByRole("listitem").filter({ hasText: "Tea shop" })).toBeVisible();
  await expect(page).toHaveScreenshot("catalogue.png", { fullPage: true, animations: "disabled" });
});
```

Off by default: a product adds a file here only for a page it names, with fixed data. The approved image is committed beside the spec in `catalogue.visual.spec.ts-snapshots/catalogue-visual-chromium.png`; every change to it is reviewed in the pull request that makes it, with the old and new images side by side.

## Quarantine list

### `e2e/quarantine.txt`

```text
# <full test title> | <issue URL> | <deadline YYYY-MM-DD>
```

A line, in the same change that quarantines the test: `AC-US-1.2 the catalogue pages through every puzzle | https://<tracker>/issues/<n> | 2026-12-14`. Two weeks unless the test strategy says otherwise.
