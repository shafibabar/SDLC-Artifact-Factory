#!/bin/bash
# Synthetic-input test for react-e2e-testing's validate-react-e2e-setup.sh.
# The baseline project is every whole-file block of the skill's templates (so
# the shipped templates must pass); each case breaks one thing. Needs no Node.
set -uo pipefail
unset RUNNER_ENVIRONMENT RUNNER_NAME
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../lib/harness.sh"
SKILL="$REPO_ROOT/skills/react-e2e-testing"
SCRIPT="$SKILL/scripts/validate-react-e2e-setup.sh"
TMP="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$TMP"' EXIT
FAILURES=0
P="$TMP/p"

baseline() {
  rm -rf "$P"; mkdir -p "$P"
  python3 -I - "$SKILL/templates" "$P" <<'PY'
import os, re, sys
tdir, out = sys.argv[1:3]
for name in sorted(os.listdir(tdir)):
    text = open(os.path.join(tdir, name), encoding="utf-8").read()
    for m in re.finditer(r"^### `([^`]+)`\n\n```[a-z]*\n(.*?)\n```", text, re.S | re.M):
        path = os.path.join(out, m.group(1))
        os.makedirs(os.path.dirname(path), exist_ok=True)
        open(path, "w", encoding="utf-8").write(m.group(2) + "\n")
os.makedirs(os.path.join(out, "e2e/visual/catalogue.visual.spec.ts-snapshots"), exist_ok=True)
PY
}

# edit <file> <python expression on s>
edit() {
  python3 -I - "$P/$1" "$2" <<'PY'
import sys
p, expr = sys.argv[1], sys.argv[2]
s = open(p, encoding="utf-8").read()
new = eval(expr, {"s": s})
assert new != s, f"edit changed nothing in {p}"
open(p, "w", encoding="utf-8").write(new)
PY
}

# expect <case> <exit> <text or ->
expect() {
  local name="$1" want="$2" text="$3" out rc
  out="$(bash "$SCRIPT" "$P" 2>&1)"; rc=$?
  if [ "$rc" -ne "$want" ]; then
    echo "FAIL: $name: exit $rc, wanted $want"; echo "$out" | sed 's/^/    /'; FAILURES=$((FAILURES + 1)); return
  fi
  if [ "$text" != "-" ] && ! grep -F -- "$text" > /dev/null <<< "$out"; then
    echo "FAIL: $name: output lacks '$text'"; echo "$out" | sed 's/^/    /'; FAILURES=$((FAILURES + 1)); return
  fi
  echo "PASS: $name"
}

baseline; expect "shipped templates are clean" 0 "0 FAIL"

baseline; edit package.json 's.replace("\"@playwright/test\": \"1.65.1\"", "\"@playwright/test\": \"^1.65.1\"")'
expect "caret pin" 1 "FAIL PIN"

baseline; mkdir -p "$P/ci"; printf 'image: mcr.microsoft.com/playwright:v1.64.0-noble\n' > "$P/ci/job.yaml"
expect "image of another version" 1 "FAIL IMAGE"

baseline; edit playwright.config.ts 's.replace("retries: 1,", "retries: 2,")'
expect "two retries" 1 "FAIL CONFIG"

baseline; edit playwright.config.ts 's.replace("  forbidOnly: true,\n", "")'
expect "no forbidOnly" 1 "forbidOnly"

baseline; edit playwright.config.ts 's.replace("  failOnFlakyTests: selection !== \"quarantine\",\n", "")'
expect "no failOnFlakyTests" 1 "failOnFlakyTests"

baseline; edit playwright.config.ts 's.replace("trace: \"on-first-retry\"", "trace: \"retain-on-failure\"")'
expect "trace mode" 1 "on-first-retry"

baseline; edit playwright.config.ts 's.replace("baseURL: target.web", "baseURL: process.env.E2E_BASE_URL")'
expect "address from the environment" 1 "FAIL GUARD"

baseline; edit e2e/journeys/borrowing.spec.ts 's.replace("test(\"AC-US-1.2", "test.skip(\"AC-US-1.2")'
expect "test.skip" 1 "FAIL SKIP"

baseline; edit e2e/journeys/borrowing.spec.ts 's.replace("test(\"AC-US-1.2", "test.only(\"AC-US-1.2")'
expect "test.only" 1 "FAIL ONLY"

baseline; edit e2e/journeys/borrowing.spec.ts 's.replace("  await checkpoint(\"catalogue\");", "  await page.waitForTimeout(2000);\n  await checkpoint(\"catalogue\");")'
expect "fixed wait" 1 "FAIL SLEEP"

baseline; edit e2e/journeys/borrowing.spec.ts 's.replace("  await checkpoint(\"catalogue\");", "  await expect.poll(async () => page.getByRole(\"heading\").isVisible()).toBe(true);\n  await checkpoint(\"catalogue\");")'
expect "expect.poll on the page" 1 "FAIL POLL"

baseline; edit e2e/journeys/borrowing.spec.ts 's.replace("page.getByRole(\"textbox\", { name: \"Borrower name\" })", "page.getByLabel(\"Borrower name\")")'
expect "getByLabel in a scanning spec" 1 "FAIL LABEL"

baseline; edit e2e/journeys/remote-failure.spec.ts 's.replace("  await checkpoint(\"catalogue-unavailable\");", "  await page.locator(\"main\").ariaSnapshot();\n  await checkpoint(\"catalogue-unavailable\");")'
expect "ariaSnapshot in a scanning spec" 1 "FAIL LABEL"

baseline; printf 'import { test } from "@playwright/test";\ntest("x", async ({ page }) => { await page.getByLabel("Name").fill("a"); });\n' > "$P/e2e/journeys/no-scan.spec.ts"
expect "getByLabel where nothing scans" 0 "0 FAIL"

baseline; edit .gitignore 's.replace("e2e/.auth/\n", "")'
expect "saved session not ignored" 1 "FAIL AUTH"

baseline; edit e2e/support/axe.ts 's.replace("\"wcag22aa\"", "\"best-practice\"")'
expect "no wcag22aa tag" 1 "wcag22aa"

baseline; edit e2e/support/axe.ts 's.replace(".withTags(WCAG22_AA_TAGS)", ".withTags(WCAG22_AA_TAGS).disableRules([\"color-contrast\"])")'
expect "contrast switched off" 1 "FAIL AXE"

baseline; edit e2e/support/axe.ts 's.replace(".withTags(WCAG22_AA_TAGS)", ".withTags(WCAG22_AA_TAGS).options({})")'
expect "options after tags" 1 ".options()"

baseline; edit e2e/journeys/borrowing.spec.ts 's.replace("  await checkpoint(\"catalogue\");", "  await expect(page).toHaveScreenshot(\"x.png\");\n  await checkpoint(\"catalogue\");")'
expect "screenshot outside e2e/visual" 1 "FAIL SCREENSHOT"

baseline; rm -rf "$P/e2e/visual/catalogue.visual.spec.ts-snapshots"
expect "no committed approved images" 1 "-snapshots/"

baseline; edit .github/workflows/react-e2e.yml 's.replace("  workflow_dispatch: # by hand\n", "  workflow_dispatch: # by hand\n  pull_request:\n")'
expect "pull-request trigger" 1 "FAIL PRTRIGGER"

baseline; edit .github/workflows/react-e2e.yml 's.replace("permissions:\n  contents: read\n", "")'
expect "no permissions" 1 "FAIL PERMISSIONS"

baseline; edit .github/workflows/react-e2e.yml 's.replace("  workflow_dispatch: # by hand\n", "  workflow_dispatch: # by hand\n  release:\n    types: [published]\n")'
expect "release trigger as the gate" 1 "FAIL RELEASE"

baseline; printf 'name: release\non:\n  workflow_dispatch:\npermissions:\n  contents: read\njobs:\n  react-e2e:\n    uses: ./.github/workflows/react-e2e.yml\n  publish:\n    runs-on: ubuntu-26.04\n    steps:\n      - run: echo publish\n' > "$P/.github/workflows/release.yml"
expect "publish without needs" 1 "does not need"

baseline; printf 'name: release\non:\n  workflow_dispatch:\npermissions:\n  contents: read\njobs:\n  react-e2e:\n    uses: ./.github/workflows/react-e2e.yml\n  publish:\n    needs: [react-e2e]\n    runs-on: ubuntu-26.04\n    steps:\n      - run: echo publish\n' > "$P/.github/workflows/release.yml"
expect "publish that needs the suite" 0 "0 FAIL"

baseline; printf 'import { defineConfig } from "vitest/config";\nexport default defineConfig({ test: { environment: "jsdom" } });\n' > "$P/vitest.config.ts"
expect "vitest collects e2e specs" 1 "FAIL VITEST"

baseline; printf 'import { defineConfig } from "vitest/config";\nexport default defineConfig({ test: { include: ["src/**/*.test.{ts,tsx}"], exclude: ["e2e/**"] } });\n' > "$P/vitest.config.ts"
expect "vitest kept to src" 0 "0 FAIL"

baseline; printf 'AC-US-1.2 page | no issue\n' >> "$P/e2e/quarantine.txt"
expect "malformed quarantine line" 1 "FAIL QUARANTINE"

out="$(bash "$SCRIPT" 2>&1)"; rc=$?
if [ "$rc" -eq 2 ]; then echo "PASS: usage"; else echo "FAIL: usage: exit $rc"; FAILURES=$((FAILURES + 1)); fi

if [ "$FAILURES" -eq 0 ]; then echo "PASS: validate-react-e2e-setup.sh (all cases)"; exit 0; fi
echo "FAIL: validate-react-e2e-setup.sh ($FAILURES cases)"; exit 1
