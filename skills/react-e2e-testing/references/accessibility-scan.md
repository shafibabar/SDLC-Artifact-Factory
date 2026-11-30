# The Accessibility Scan in the Real Browser

Self-contained. Read when adding a checkpoint, judging a scan result, proposing an exclusion, or deciding what the browser suite must check that component tests cannot. Target: WCAG 2.2 AA (product owner, 2026-11-26); any violation blocks and exclusions are listed and approved (2026-11-30). Run on 2026-11-30 with @axe-core/playwright 4.14.1 (axe-core 4.14.1) and Playwright 1.65.1.

## The rule

At every journey checkpoint (after each step that shows a new state, and right after reaching a remote), `checkpoint("<name>")` runs axe with the tags `wcag2a`, `wcag2aa`, `wcag21a`, `wcag21aa` and `wcag22aa`. Any violation fails the test unless `e2e/axe-exclusions.txt` lists that rule on that element with a reason and the product owner's approval and date. `react-component-testing` switches off exactly two rules in jsdom, `color-contrast` and `target-size`, because jsdom has no layout or colours; this scan is where they are checked.

## What the scan helper gets right, and why

| Trap | What happens | In the helper |
|---|---|---|
| `new AxeBuilder({ page }).analyze()` with no tags | Runs every enabled rule, best practices included; `target-size` is not among them | `withTags` with the five tags |
| `withTags(["wcag22aa"])` alone | Tags are not cumulative: it runs only `target-size` | All five tags |
| `target-size` "is disabled by default" | It is, but a `wcag22aa` tag in `runOnly` runs it | Seen: `targetSizeRan: true` in every scan; the helper fails a scan where it did not run |
| `.options({...})` after `withTags` | Replaces the whole options object, tags included | Never called |
| `disableRules` called twice | The second call discards the first | Never called; exclusions are per element, after the scan |
| Reading only `violations` | Contrast that axe could not measure (a gradient or image behind text, overlap, pseudo-content) lands in `incomplete` and passes silently | Every `incomplete` finding is written to the scan file; the checker prints it as `NEEDS-REVIEW` for the report |
| Scanning while the page still changes | Results describe a half-drawn page | The caller asserts the visible outcome first; the helper waits for `document.fonts.ready` |

Seen in the lab, on a page made for it: grey `#aaaaaa` text on white was a `color-contrast` violation; two adjacent 8 px buttons were each a `target-size` violation; text on a `linear-gradient` background came back `incomplete` for `color-contrast` and was printed `NEEDS-REVIEW ... contrast not measured`. The run failed with `FAIL AXE` lines for the three violations.

## Incomplete results

`incomplete` is not a pass. Each one is checked by hand (a contrast checker on the colours actually rendered, at the state the scan saw) and the result is written in the report's accessibility table. It does not block by itself; an unresolved contrast finding on a page the product owner has not reviewed is raised with the report.

## Exclusions

`<rule id> | <element target as axe reports it, JSON> | <reason> | <approved by, YYYY-MM-DD>`, one element per line, for example a third-party widget the product cannot change. A whole rule is never switched off, and `color-contrast` and `target-size` are never excluded wholesale. The checker prints each excluded finding as `EXCLUDED` and fails a line with no reason or approval.

## Known problem: Firefox crashes after a scan

**Cause found (2026-11-30): a Firefox bug, not the product's setup.** With Playwright 1.65.1's Firefox (159.0, build 1572), the page crashes ("Page crashed") when a Playwright `getByLabel` (or `ariaSnapshot`) runs after axe-core 4.14.1 has read `ariaLabelledByElements` on an element with `aria-labelledby`. Rules that do so include `aria-allowed-attr` and `target-size`; `color-contrast` and `html-has-lang` do not. Chromium 159 and WebKit 27.2 are not affected.

Narrowed one change at a time, without the cluster (the app served locally): crashed with one worker, Firefox alone, direct URL or through the shell, after `networkidle`, after the list had loaded, after a reload before the scan, with `disableRules` for `target-size` or `color-contrast`, with `include("section")`, in legacy mode, and with raw `axe.run` (no `@axe-core/playwright`). Did not crash: no scan; a scan of `html-has-lang` only; `axe.teardown()` did not help. A static copy of the page crashed too, so Module Federation, CORS and React are not involved. Minimal case (3 of 3 crashes):

```html
<section aria-labelledby="h"><h1 id="h">C</h1><input aria-label="Borrower name"></section>
```

axe-core `aria-allowed-attr` run, then `page.getByLabel("Borrower name").count()`. Without the scan, after `page.reload()`, or with `getByRole("textbox", { name: "Borrower name" })`, `getByText` or a CSS locator: no crash.

Official trackers: Playwright issue #44135 ("Firefox 'Page crashed' on getByLabel() after axe-core runs on a page with an aria-labelledby region"), closed as a duplicate of #43967; a reply there names Mozilla bug 2090055 and says the fix (Firefox build 1575, PR #43982) is on Playwright's main branch, not in 1.65.1. axe-core issue #5549 reports the same trigger (`ariaLabelledByElements` in Firefox 159), open.

**Workaround in this skill (product owner, 2026-11-30), two parts, both needed:**

1. In every file that scans, controls are found with `getByRole(role, { name })`, never `getByLabel` or `ariaSnapshot`. `validate-react-e2e-setup.sh` fails `getByLabel` and `ariaSnapshot` there (rule `LABEL`, a FAIL because the crash is certain in the release run).
2. In Firefox only, the scan helper hides the page's `aria*Elements` reflection properties (`ariaLabelledByElements` and its siblings) for the duration of the scan and restores them after, so axe-core reads the `aria-labelledby` attribute, as axe-core 4.12 did. Without it, `getByRole` alone was not enough: a full release run still crashed Firefox on a second scan and on `getByRole("status")` after a scan.

Seen: `getByRole` alone, three of three Firefox release runs before the helper change failed on AC-US-1.1 and AC-US-1.2; with both parts, three release runs in the kind cluster passed in Chromium, Firefox and WebKit (journeys 9 of 9, smoke 3 of 3, 12 scans each). With the helper change, an `aria-labelledby` pointing at an empty element was still reported (`label` violation), as without it. `getByLabel` still crashed with the helper change, so part 1 stays. The scan helper does not hide the properties inside iframes.

Revisit when a Playwright release ships Firefox build 1575 or later: then remove the helper change and re-run the release run before removing the `LABEL` check.

## What jsdom cannot test, and where it is checked here

`react-component-testing` hands these to the browser suite. Each needs a journey that reaches the page and a checkpoint or an assertion there:

| Item | Checked here by |
|---|---|
| Colour contrast, colour-only links | The scan (`color-contrast`, `link-in-text-block`); `incomplete` by hand |
| Target size, overlap, visibility by layout | The scan (`target-size`); `toBeVisible()` / `toBeInViewport()` in the journey |
| Which rows a virtualised list renders when scrolled | A journey that scrolls (`mouse.wheel` or `scrollIntoViewIfNeeded`) and asserts the rows |
| Canvas, SVG layout, WebGL (charts, graphs) | A named page in the screenshot comparison (`./screenshots.md`) |
| Real navigation, form default submission | The journey's own navigation |
| Loading a federated remote | Every journey (through the shell) and the remote-failure journey |
| Workers, service workers, clipboard, file pickers | A journey using the real feature (`setInputFiles` for a picker); a service worker that intercepts requests hides them from `page.route` |
| `IntersectionObserver`, `ResizeObserver`, `matchMedia`, `scrollTo` with real values | A journey at the viewport that matters (`page.setViewportSize`) |
| CSS that hides or shows something | `toBeVisible()` / `toBeHidden()` |
| A visible focus ring | Keyboard steps (`keyboard.press("Tab")`) and `toBeFocused()`; the ring itself on a named screenshot page |
| A real screen reader's announcement | Not here: the manual pass in `uat-plan` |

axe states it finds on average 57% of WCAG issues automatically. A clean scan is part of the evidence, never the whole; keyboard steps in the journeys and the manual pass carry the rest.
