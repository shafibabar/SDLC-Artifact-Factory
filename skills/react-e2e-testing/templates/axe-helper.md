# The Accessibility Scan Helper

Self-contained. Copy unchanged when setting up the browser suite; read `../references/accessibility-scan.md` before changing it or adding an exclusion. It ran on 2026-11-30 with @axe-core/playwright 4.14.1 in Chromium and WebKit; in Firefox see the known problem in that reference.

### `e2e/support/axe.ts`

```ts
// e2e/support/axe.ts: the accessibility scan run at every journey checkpoint.
// WCAG 2.0, 2.1 and 2.2 A and AA tags, colour contrast and target size included.
// Any violation fails the test unless e2e/axe-exclusions.txt lists that rule and
// element with a reason and the product owner's approval.
import AxeBuilder from "@axe-core/playwright";
import { expect, type Page, type TestInfo } from "@playwright/test";
import { existsSync, mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { join } from "node:path";

export const WCAG22_AA_TAGS = ["wcag2a", "wcag2aa", "wcag21a", "wcag21aa", "wcag22aa"];
const EXCLUSIONS = "e2e/axe-exclusions.txt";

type Exclusion = { rule: string; target: string };

// <rule id> | <element selector as axe reports it> | <reason> | <approved by, YYYY-MM-DD>
function readExclusions(): Exclusion[] {
  if (!existsSync(EXCLUSIONS)) return [];
  return readFileSync(EXCLUSIONS, "utf8")
    .split("\n")
    .map((line) => line.trim())
    .filter((line) => line && !line.startsWith("#"))
    .map((line, index) => {
      const [rule, target, reason, approval] = line.split("|").map((part) => part.trim());
      if (!rule || !target || !reason || !/\d{4}-\d{2}-\d{2}/.test(approval ?? ""))
        throw new Error(`${EXCLUSIONS}:${index + 1}: needs "<rule> | <selector> | <reason> | <approved by, date>"`);
      return { rule, target };
    });
}

export async function scan(page: Page, testInfo: TestInfo, checkpoint: string): Promise<void> {
  // Settle first: the caller has already asserted the visible outcome of the
  // step; fonts must be loaded too, or contrast is measured on fallback text.
  await page.evaluate(() => document.fonts.ready.then(() => undefined));
  // One call that sets the tags; never .options() afterwards (it replaces them).
  const results = await new AxeBuilder({ page }).withTags(WCAG22_AA_TAGS).analyze();
  const ran = new Set([...results.passes, ...results.violations, ...results.incomplete, ...results.inapplicable].map((r) => r.id));
  const excluded = readExclusions();
  const isExcluded = (rule: string, target: unknown) =>
    excluded.some((e) => e.rule === rule && e.target === JSON.stringify(target));
  const blocking = results.violations.flatMap((v) =>
    v.nodes.filter((n) => !isExcluded(v.id, n.target)).map((n) => `${v.id} ${JSON.stringify(n.target)}: ${n.failureSummary ?? v.help}`),
  );
  const record = {
    checkpoint,
    project: testInfo.project.name,
    test: testInfo.title,
    retry: testInfo.retry,
    url: page.url(),
    tags: WCAG22_AA_TAGS,
    targetSizeRan: ran.has("target-size"),
    colorContrastRan: ran.has("color-contrast"),
    violations: results.violations.map((v) => ({ id: v.id, impact: v.impact, nodes: v.nodes.map((n) => ({ target: n.target, summary: n.failureSummary })) })),
    incomplete: results.incomplete.map((v) => ({ id: v.id, nodes: v.nodes.map((n) => ({ target: n.target, summary: n.failureSummary })) })),
  };
  const dir = join(process.env.E2E_RESULTS_DIR ?? "e2e-results", "axe", process.env.E2E_SELECTION ?? "journeys");
  mkdirSync(dir, { recursive: true });
  const name = `${testInfo.project.name}-${testInfo.testId}-${testInfo.retry}-${checkpoint}`.replace(/[^A-Za-z0-9.-]+/g, "_");
  writeFileSync(join(dir, `${name}.json`), JSON.stringify(record, null, 2));
  await testInfo.attach(`axe ${checkpoint}`, { body: JSON.stringify(record, null, 2), contentType: "application/json" });
  expect(record.targetSizeRan, "target-size did not run: the scan is not WCAG 2.2 AA").toBe(true);
  expect(record.colorContrastRan, "color-contrast did not run").toBe(true);
  expect(blocking, `accessibility violations at checkpoint "${checkpoint}"`).toEqual([]);
}
```

### `e2e/axe-exclusions.txt`

```text
# <axe rule id> | <element target as axe reports it, JSON> | <reason> | <approved by, YYYY-MM-DD>
```

An exclusion is one rule on one element (the target exactly as axe reports it, as JSON), with the reason and the product owner's approval and date. A whole rule is never switched off: no `disableRules`, no `.options()`. `check-react-e2e-run.sh` reads the same file, prints each excluded finding as `EXCLUDED`, and fails a line without a reason or an approval.

Each scan writes `<E2E_RESULTS_DIR>/axe/<selection>/<project>-<test>-<retry>-<checkpoint>.json` with the tags, whether `target-size` and `color-contrast` ran, every violation and every `incomplete` finding. The checker fails the run on a violation, on a scan without the five tags or without those two rules, and on a journeys or smoke selection with no scan at all; it prints each `incomplete` finding as `NEEDS-REVIEW` for the report.
