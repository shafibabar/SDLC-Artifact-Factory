# Accessibility in Component Tests

Self-contained. Use when adding axe to a component test, reading its result, or deciding what a component test can and cannot say about accessibility. Target: WCAG 2.2 level AA (D048). Versions: jest-axe 11.0.0 with axe-core 4.12.1 (its exact dependency; 4.14.1 is the latest axe-core), Vitest 5.1.2, jsdom 31.0.1. "Seen" means run in the lab on 2026-11-29. `react-accessibility` owns what accessible markup is; this file owns how a component test checks it.

## The rule (product owner, 2026-11-29)

axe runs on the WCAG 2.0, 2.1 and 2.2 level A and AA rules for **every state** of a component (loading, empty, error, permission-denied, populated, and each open or invalid state), and **any violation fails the test**. Colour contrast and target size cannot be measured in jsdom; they are checked by the real-browser scan in `react-e2e-testing`.

## The call

```ts
export const WCAG_TAGS = ["wcag2a", "wcag2aa", "wcag21a", "wcag21aa", "wcag22aa"];
export const BROWSER_ONLY_RULES = ["color-contrast", "target-size"];

axe(container, {
  runOnly: { type: "tag", values: WCAG_TAGS },
  rules: Object.fromEntries(BROWSER_ONLY_RULES.map((id) => [id, { enabled: false }])),
});
```

- Tags are not cumulative: AA needs every A and AA tag listed. axe-core has no `wcag22a` tag; `wcag22aa` holds only `target-size`.
- The rules are switched off **in the same call** because `runOnly` tags switch them back on. jest-axe turns the colour rules off through a global setting, and a per-run tag list overrides that; only a per-run `rules` entry wins over tags.

What the lab saw on one page (8 px button, low-contrast text, an image without `alt`, an undecorated link):

| Call | color-contrast | link-in-text-block | target-size | image-alt |
|---|---|---|---|---|
| `axe(container)` (jest-axe defaults) | not run | not run | not run (off by default in axe-core) | violation |
| `runOnly` tags only | **incomplete** | inapplicable | **pass for an 8 px button** | violation |
| The template's call | not run | not run | not run | violation |

So with tags alone, contrast comes back "incomplete", which `toHaveNoViolations` ignores, and target size passes what a browser would fail. Both are wrong answers, so exactly these two are off here and on in the browser scan, as the product owner decided. `link-in-text-block` came back "inapplicable" in jsdom and `color-contrast-enhanced` is AAA (outside the tags), so neither is switched off. (The lab's template call also switched those two off; the narrower list is a 2026-11-30 change and was not re-run.)

## Registering the matcher under Vitest

jest-axe documents Jest only, but its matcher works with Vitest's `expect.extend` (seen). It ships no types: the template adds a small `src/test/jest-axe.d.ts` and a `toHaveNoViolations` declaration on Vitest's `Matchers`. `jest-axe/extend-expect` needs Vitest `globals`; the template calls `expect.extend(toHaveNoViolations)` instead. vitest-axe is not used: its stable release is 0.1.0 from 2022.

Run axe with real timers; axe-core does not work while timers are faked.

## What axe in jsdom does not check

| Not checked here | How it is checked |
|---|---|
| Colour contrast (1.4.3, 1.4.11), link distinguished by colour alone (1.4.1) | `react-e2e-testing`'s browser scan, and the design tokens in `react-accessibility` |
| Target size (2.5.8) | `react-e2e-testing`'s browser scan |
| Keyboard operation, focus order, focus trap and focus return (2.1.1, 2.4.3, 2.4.7) | Here, with user-event: `user.tab()`, `user.keyboard("{Escape}")`, `expect(el).toHaveFocus()` |
| A `div role="button"` that has no key handler | Here, by pressing Enter and Space with user-event; seen: such a div passed axe and `getByRole` |
| Reduced motion, zoom and reflow, real screen-reader output | Browser scan and the manual passes in `uat-plan` |

No percentage of issues "caught by axe" is claimed here: none is sourced for this setup. axe finds only what its rules can see in the markup it is given.

## Focus assertions to write by hand

- A dialog: focus moves inside on open, Tab and Shift+Tab stay inside, Escape closes it, focus returns to the control that opened it.
- A form error: focus moves to the first invalid field or the error summary, and the field has `aria-invalid` and a described-by message.
- A custom control: every action works with the keyboard, and its state is exposed (`aria-expanded`, `aria-checked`, `aria-selected`).
