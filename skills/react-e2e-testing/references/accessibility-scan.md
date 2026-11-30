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

## Known problem: Firefox crashed after a scan

In the lab, Firefox (Playwright 1.65.1's build, macOS arm64) crashed the page ("Page crashed") during or right after the axe scan on the page where the remote was loaded through the shell, in both attempts of two tests, on every release run tried (3 runs). The same scans passed in Chromium and WebKit; Firefox passed the remote-failure journey and, without a scan, the same steps. Isolating it did not converge: a reduced page or a single rule crashed in some attempts and not in others. The release run therefore failed on Firefox, which is the correct outcome until the cause is found; whether it reproduces on Linux was not run. Treat it as an open issue: a quarantine line per affected test with an issue and a deadline is allowed, dropping Firefox or the scan is not.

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
