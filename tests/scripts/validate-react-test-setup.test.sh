#!/bin/bash
# Synthetic-input test for react-component-testing's validate-react-test-setup.sh.
# The baseline project is every whole-file block of the skill's templates (so the
# shipped templates must pass); each case breaks one thing. Needs no Node.
set -uo pipefail
unset RUNNER_ENVIRONMENT RUNNER_NAME
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../lib/harness.sh"
SKILL="$REPO_ROOT/skills/react-component-testing"
SCRIPT="$SKILL/scripts/validate-react-test-setup.sh"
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
os.makedirs(os.path.join(out, "src/components"), exist_ok=True)
open(os.path.join(out, "src/components/GameList.tsx"), "w").write("export function GameList() {\n  return null;\n}\n")
PY
}
# edit <file> <python expression over s>
edit() {
  python3 -I - "$P/$1" "$2" <<'PY'
import sys
p, expr = sys.argv[1:3]
s = open(p, encoding="utf-8").read()
s2 = eval(expr)
if s2 == s:
    sys.exit("edit changed nothing: " + expr)
open(p, "w", encoding="utf-8").write(s2)
PY
}
expect() {
  local name="$1" want="$2" pattern="$3"
  local out code
  out="$(/bin/bash "$SCRIPT" "$P" 2>&1)"; code=$?
  if [ "$code" -eq "$want" ] && grep -E -- "$pattern" > /dev/null <<<"$out"; then
    echo "PASS: $name"
  else
    echo "FAIL: $name (exit $code, want $want /$pattern/)"; printf '%s\n' "$out" | sed 's/^/    /' | head -12
    FAILURES=$((FAILURES + 1))
  fi
}
case_() { baseline; edit "$2" "$3" || { echo "FAIL: $1 (fixture edit)"; FAILURES=$((FAILURES + 1)); return; }; expect "$1" "$4" "$5"; }

baseline
expect "the shipped templates pass" 0 "^0 FAIL, 1 WARN$"
expect "the one fireEvent (defaultPrevented) is a WARN" 0 "WARN src/components/ReservationForm.test.tsx: fireEvent"

case_ "a caret range on vitest" package.json 's.replace("\"vitest\": \"5.1.2\"", "\"vitest\": \"^5.1.2\"")' 1 'vitest is "\^5.1.2"'
case_ "coverage-v8 not matching vitest" package.json 's.replace("\"@vitest/coverage-v8\": \"5.1.2\"", "\"@vitest/coverage-v8\": \"5.1.1\"")' 1 "differs from vitest"
case_ "vitest-runner not matching core" package.json 's.replace("\"@stryker-mutator/vitest-runner\": \"10.1.1\"", "\"@stryker-mutator/vitest-runner\": \"10.1.0\"")' 1 "differs from @stryker-mutator/core"
case_ "jsdom missing" package.json 's.replace("\"jsdom\": \"31.0.1\",", "")' 1 "jsdom is not a dependency"
case_ "Node 20 in .nvmrc" .nvmrc 's.replace("22.23.5", "20.19.0")' 1 "must name Node 22"
case_ "engines open to any later Node" package.json 's.replace(">=22.12.0 <23", ">=22.12.0")' 1 "engines.node must hold the app to Node 22"
case_ "a script updating snapshots" package.json 's.replace("\"test\": \"vitest run\"", "\"test\": \"vitest run -u\"")' 1 "updates snapshots"

case_ "no coverage.include" vitest.config.ts 's.replace("      include: [\"src/**/*.{ts,tsx}\"],\n", "")' 1 "coverage.include must cover all of src"
case_ "istanbul provider" vitest.config.ts 's.replace("provider: \"v8\"", "provider: \"istanbul\"")' 1 "provider must be v8"
case_ "an 80% threshold" vitest.config.ts 's.replace("lines: 100", "lines: 80")' 1 "thresholds must be 100"
case_ "thresholds without perFile" vitest.config.ts 's.replace(", perFile: true", "")' 1 "thresholds must be 100"
case_ "no json-summary reporter" vitest.config.ts 's.replace(", \"json-summary\"", "")' 1 "must include \"json\" and \"json-summary\""
case_ "__fixtures__ not excluded" vitest.config.ts 's.replace(", \"**/__fixtures__/**\"", "")' 1 "test-support folder __fixtures__"
case_ "happy-dom instead of jsdom" vitest.config.ts 's.replace("environment: \"jsdom\"", "environment: \"happy-dom\"")' 1 "environment must be jsdom"
case_ "Playwright specs not excluded" vitest.config.ts 's.replace("\"e2e/**\", \"**/*.spec.ts\"", "\"dist/**\"")' 0 "WARN vitest.config.ts: Vitest's default include"

case_ "MSW 2's onUnhandledRequest" src/test/server.ts 's.replace("server.listen({", "server.listen({ onUnhandledRequest: \"error\",")' 1 "onUnhandledRequest is ignored by MSW 3"
case_ "onUnhandledFrame warn" src/test/server.ts 's[:s.index("server.listen(")] + "server.listen({ onUnhandledFrame: \"warn\" });\n}\n"' 1 "must fail the test, not warn"
case_ "a callback that only calls defaults.error()" src/test/server.ts 's[:s.index("server.listen(")] + "server.listen({ onUnhandledFrame: ({ defaults }) => defaults.error() });\n}\n"' 1 "callback must throw"
case_ "onUnhandledFrame error is a WARN" src/test/server.ts 's[:s.index("server.listen(")] + "server.listen({ onUnhandledFrame: \"error\" });\n}\n"' 0 "errors the request only"
case_ "listen without onUnhandledFrame" src/test/server.ts 's[:s.index("server.listen(")] + "server.listen();\n}\n"' 1 "without onUnhandledFrame"
case_ "axe without target-size switched off" src/test/axe.ts 's.replace(", \"target-size\"", "")' 1 "axe must run with runOnly"
case_ "axe without the 2.2 tag" src/test/axe.ts 's.replace(", \"wcag22aa\"", "")' 1 "axe must run with runOnly"

case_ "a Stryker disable comment without approval" src/components/GameList.tsx '"// Stryker disable next-line all: noise\n" + s' 1 "a .Stryker disable. comment with no approved entry"
baseline; edit src/components/GameList.tsx '"// Stryker disable next-line all: noise\n" + s'
FP="$(python3 -I -c 'import hashlib; print(hashlib.sha256(b"// Stryker disable next-line all: noise").hexdigest()[:12])')"
printf 'src/components/GameList.tsx | lines %s | approved 2026-11-29 | Approved for the lab only, a real reason here\n' "$FP" >> "$P/mutation/exclusions.txt"
expect "the same comment with an approved entry" 0 "^0 FAIL"
case_ "a v8 ignore comment without approval" src/components/GameList.tsx '"/* v8 ignore next */\n" + s' 1 "coverage-ignore comments with no approved entry"

case_ "StrykerJS break set" stryker.config.json 's.replace("\"break\": null", "\"break\": 100")' 1 "thresholds.break must be null"
case_ "StrykerJS incremental" stryker.config.json 's.replace("\"incremental\": false", "\"incremental\": true")' 1 "incremental must be off"
case_ "StrykerJS without the json reporter" stryker.config.json 's.replace(",\n    \"json\"\n", "\n")' 1 "reporters must include json"
case_ "a TypeScript 7 pin with StrykerJS 10.1.1" package.json 's.replace("\"typescript\": \"6.0.3\"", "\"typescript\": \"7.0.2\"")' 1 "typescript 7.0.2: StrykerJS 10.1.1 crashed"
case_ "a TypeScript range" package.json 's.replace("\"typescript\": \"6.0.3\"", "\"typescript\": \"^6.0.3\"")' 1 'typescript is "\^6.0.3"'
case_ "TypeScript missing" package.json 's.replace("\"typescript\": \"6.0.3\",", "")' 1 "typescript is not a dependency"
case_ "the old tsconfigFile workaround" stryker.config.json 's.replace("\"incremental\": false", "\"incremental\": false,\n  \"tsconfigFile\": \"stryker-no-tsconfig.json\"")' 1 "names no file: that was the TypeScript 7 workaround"
case_ "ignoreStatic is a WARN" stryker.config.json 's.replace("\"incremental\": false", "\"incremental\": false, \"ignoreStatic\": true")' 0 "WARN stryker.config.json: ignoreStatic hides mutants"
case_ "mutate not negating test support" stryker.config.json 's.replace("\"!src/test/**\",", "")' 1 "mutate must cover src"

case_ "a release trigger on the mutation workflow" .github/workflows/mutation.yml 's.replace("on:\n", "on:\n  release:\n    types: [published]\n", 1)' 1 "triggered by release"
case_ "a schedule every two months" .github/workflows/mutation.yml 's.replace("\"17 4 1 * *\"", "\"17 4 1 */2 *\"")' 1 "less often than monthly"
case_ "no schedule" .github/workflows/mutation.yml 's.replace("  schedule:\n    - cron: \"17 4 1 * *\" # monthly, the default; a product may run more often, never less\n", "")' 1 "no schedule"
case_ "no workflow_call" .github/workflows/mutation.yml 's.replace("  workflow_call:", "  repository_dispatch:")' 1 "no workflow_call"
case_ "a publish job that does not wait" .github/workflows/release.yml 's.replace("    needs: [mutation] # a failed, waiver-needed or cancelled mutation run means no release\n", "")' 1 "publish job needs"
case_ "snapshots updated in CI" .github/workflows/react-ci.yml 's.replace("run: npm run typecheck", "run: npx vitest run -u")' 1 "updates snapshots in CI"

case_ "a test-id query is a WARN" src/components/GameList.test.tsx 's.replace("screen.findByRole(\"list\")", "screen.findByTestId(\"list\")")' 0 "ByTestId query"
case_ "vi.mock of an own module is a WARN" src/components/GameList.test.tsx '"vi.mock(\"./useGames\");\n" + s' 0 "mocks the app.s own module"
case_ "default fake timers with user-event is a WARN" src/hooks/useDebouncedValue.test.tsx 's.replace("vi.useFakeTimers({ shouldAdvanceTime: true })", "vi.useFakeTimers()")' 0 "without shouldAdvanceTime"
case_ "a container snapshot is a WARN" src/components/GameList.test.tsx 's.replace("expect(await checkA11y(container)).toHaveNoViolations();", "expect(container).toMatchSnapshot();", 1)' 0 "rendered-container snapshot"

out="$(/bin/bash "$SCRIPT" a b 2>&1)"; code=$?
if [ "$code" -eq 2 ]; then echo "PASS: usage"; else echo "FAIL: usage (exit $code)"; FAILURES=$((FAILURES + 1)); fi

if [[ $FAILURES -eq 0 ]]; then echo "PASS: validate-react-test-setup"; else echo "FAIL: $FAILURES case(s)"; exit 1; fi
