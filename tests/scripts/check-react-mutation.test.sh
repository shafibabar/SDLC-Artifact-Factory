#!/bin/bash
# Synthetic-input test for react-component-testing's check-react-mutation.sh
# (decision D048 B): hand-made StrykerJS JSON reports; needs no Node or StrykerJS.
set -uo pipefail
unset RUNNER_ENVIRONMENT RUNNER_NAME
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../lib/harness.sh"
SCRIPT="$REPO_ROOT/skills/react-component-testing/scripts/check-react-mutation.sh"
TMP="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$TMP"' EXIT
FAILURES=0

# fixture <dir> <python that edits: files (path -> text), mutants (path -> list of
#          (status, line, col, end_col, mutator, replacement)), config, recheck (same shape or None),
#          disk_extra (path -> text written to disk only)>
# Default: src/a.ts with 20 Killed mutants; test, test support, generated and type-only files.
fixture() {
  rm -rf "$1"; mkdir -p "$1/reports/mutation" "$1/mutation"
  python3 -I - "$1" "$2" <<'PY'
import json, os, sys
root, change = sys.argv[1:3]
files = {"src/a.ts": "export function fee(n: number): number {\n  return n > 2 ? n * 2 : n + 1;\n}\nexport const label = \"fee\";\n"}
mutants = {"src/a.ts": [("Killed", 2, 10, 15, "EqualityOperator", "n >= 2")] * 20}
disk_extra = {"src/a.test.ts": "it('a', () => {});\n", "src/test/setup.ts": "export const s = 1;\n",
              "src/api/generated.ts": "// @generated DO NOT EDIT\nexport const x = 1;\n",
              "src/types.ts": "export type Fee = {\n  amount: number;\n};\nexport interface Rate { per: number }\n",
              "stryker.config.json": "{}\n"}
config = {"testRunner": "vitest", "incremental": False, "ignoreStatic": False, "mutator": {"excludedMutations": []}, "ignorers": []}
recheck = None
exec(change)
def report(spec):
    out = {}
    for path, ms in spec.items():
        out[path] = {"language": "typescript", "source": files[path], "mutants": [
            {"id": str(i), "mutatorName": m[4], "replacement": m[5], "status": m[0],
             "location": {"start": {"line": m[1], "column": m[2]}, "end": {"line": m[1], "column": m[3]}}}
            for i, m in enumerate(ms)]}
    return {"schemaVersion": "1.0", "thresholds": {"high": 100, "low": 99, "break": None}, "files": out,
            "config": config, "framework": {"name": "StrykerJS", "version": "10.1.1"}}
for path, text in {**disk_extra, **files}.items():
    full = os.path.join(root, path); os.makedirs(os.path.dirname(full), exist_ok=True)
    open(full, "w").write(text)
json.dump(report(mutants), open(os.path.join(root, "reports/mutation/mutation.json"), "w"))
if recheck is not None:
    json.dump(report(recheck), open(os.path.join(root, "reports/mutation/recheck.json"), "w"))
PY
}

expect() {
  local name="$1" want="$2" pattern="$3"; shift 3
  local out code
  out="$(/bin/bash "$SCRIPT" "$@" 2>&1)"; code=$?
  if [ "$code" -eq "$want" ] && grep -E -- "$pattern" > /dev/null <<<"$out"; then
    echo "PASS: $name"
  else
    echo "FAIL: $name (exit $code, want $want /$pattern/)"; printf '%s\n' "$out" | sed 's/^/    /' | head -16
    FAILURES=$((FAILURES + 1))
  fi
}
P="$TMP/p"
line_for() { /bin/bash "$SCRIPT" --mode release "$P" 2>&1 | grep -E "^  src/.* [|] $1 [|] [0-9a-f]{12} [|]" | head -1 | sed 's/^  //'; }
record() { line_for "$1" | sed "s/<the reason, after checking>/$2/; s/<who>/tester/"; }
sid() { /bin/bash "$SCRIPT" --mode release "$@" 2>/dev/null | sed -n 's/.*source id \([0-9a-f]*\),.*/\1/p'; }
OUT1="'Survived', 2, 10, 15, 'EqualityOperator', 'n >= 2'"

fixture "$P" ""
expect "every mutant killed: PASS" 0 "Verdict: PASS" --mode release "$P"
expect "the result is counts" 0 "Result: 20/20 caught \(killed 20 \+ recorded 0\)" --mode release "$P"
expect "test support, generated and type-only files are listed" 0 "Type-only files \(nothing to mutate\): src/types.ts" --mode release "$P"
expect "StrykerJS's own score is shown as not the verdict" 0 "own score \(not the verdict" --mode release "$P"

fixture "$P" "mutants['src/a.ts'][0] = ($OUT1)"
expect "one survivor of twenty: WAIVER-NEEDED" 3 "Verdict: WAIVER-NEEDED" --mode release "$P"
expect "prints the record line to copy" 3 "src/a.ts:2:10 EqualityOperator \| equivalent \| [0-9a-f]{12} \|" --mode release "$P"
S="$(sid "$P")"
printf '| mutation | typescript | source %s | 19/20 | Reviewed the boundary mutant; test next sprint | 2026-11-29 |\n' "$S" > "$TMP/w.md"
expect "a matching waiver row: PASS, waived" 0 "Verdict: PASS \(waived by the product owner on 2026-11-29" --mode release --waiver "$TMP/w.md" "$P"
expect "a scheduled run never applies a waiver, and reports only" 0 "never waived" --mode scheduled --waiver "$TMP/w.md" "$P"
record equivalent "Both branches return the same for 2: checked by hand" > "$P/mutation/mutant-record.txt"
expect "the checked survivor recorded (default record file): PASS" 0 "Recorded: 1 \(equivalent 1" --mode release "$P"
expect "the old waiver names an old source id once the record changed" 0 "Verdict: PASS$" --mode release --waiver "$TMP/w.md" "$P"
printf 'src/a.ts:2:10 EqualityOperator | equivalent | 0123456789ab | todo | tester 2026-11-29\n' > "$P/mutation/mutant-record.txt"
expect "a record without a reason: INVALID" 2 "gives no reason" --mode release "$P"
printf 'src/a.ts EqualityOperator | equivalent | 0123456789ab | A real reason for it | tester 2026-11-29\n' > "$P/mutation/mutant-record.txt"
expect "a malformed record line: INVALID" 2 "malformed" --mode release "$P"
record equivalent "Both branches return the same for 2: checked by hand" | sed 's/| equivalent |/| timeout |/' > "$P/mutation/mutant-record.txt"
expect "a record of the wrong kind: FAIL" 1 "says timeout, the mutant is Survived" --mode release "$P"

fixture "$P" "mutants['src/a.ts'][:3] = [($OUT1)] * 3"
expect "17 of 20 (85%): FAIL, no waiver" 1 "90% or below: no waiver is possible" --mode release "$P"
expect "a scheduled FAIL reports only (exit 0)" 0 "Verdict: FAIL" --mode scheduled "$P"

fixture "$P" "mutants['src/a.ts'][0] = ('NoCoverage', 2, 10, 15, 'EqualityOperator', 'n >= 2')"
expect "NoCoverage is never recordable" 3 "NoCoverage; no test reaches it: write one \(never recordable\)" --mode release "$P"
printf 'src/a.ts:2:10 EqualityOperator | equivalent | %s | Nobody calls this path at all | tester 2026-11-29\n' \
  "$(python3 -I -c 'import hashlib; print(hashlib.sha256("\0".join(("src/a.ts","EqualityOperator","n > 2","n >= 2")).encode()).hexdigest()[:12])')" > "$P/mutation/mutant-record.txt"
expect "a record for a NoCoverage mutant is stale: FAIL" 1 "matches no planted mutant" --mode release "$P"

fixture "$P" ""
printf 'src/a.ts:2:10 EqualityOperator | equivalent | 0123456789ab | It used to survive here | tester 2026-11-29\n' > "$P/mutation/mutant-record.txt"
expect "a record matching no mutant fails even at 100%" 1 "cannot be waived" --mode release "$P"
printf 'src/old.ts:2:10 EqualityOperator | equivalent | 0123456789ab | The file was renamed since | tester 2026-11-29\n' > "$P/mutation/mutant-record.txt"
expect "a record for a file no longer in the run is stale in a release run" 1 "matches no planted mutant" --mode release "$P"
expect "but not judged in a scheduled run" 0 "Verdict: PASS" --mode scheduled "$P"

fixture "$P" "files['src/a.ts'] = 'export function fee(n: number): number {\n  return n > 2 ? n * 2 : n + 1;\n}\n'; mutants['src/a.ts'][0] = ($OUT1)"
REC="$(record equivalent "Both branches return the same for 2: checked by hand")"
fixture "$P" "files['src/a.ts'] = '// moved down\nexport function fee(n: number): number {\n  return n > 2 ? n * 2 : n + 1;\n}\n'; mutants['src/a.ts'][0] = ('Survived', 3, 10, 15, 'EqualityOperator', 'n >= 2')"
printf '%s\n' "$REC" > "$P/mutation/mutant-record.txt"
expect "a record follows its moved mutant" 0 "Moved: record line 1" --mode release "$P"

fixture "$P" "mutants['src/a.ts'][0] = ('Timeout', 2, 10, 15, 'EqualityOperator', 'n >= 2')"
expect "a timeout not rechecked prints the recheck command" 3 "npx stryker run stryker.recheck.config.json --mutate \"src/a.ts:2-2\"" --mode release "$P"
fixture "$P" "mutants['src/a.ts'][0] = ('Timeout', 2, 10, 15, 'EqualityOperator', 'n >= 2'); recheck = {'src/a.ts': [('Killed', 2, 10, 15, 'EqualityOperator', 'n >= 2')]}"
expect "a timeout killed on the longer recheck counts killed" 0 "Killed by a test: 20" --mode release --recheck "$P/reports/mutation/recheck.json" "$P"
fixture "$P" "mutants['src/a.ts'][0] = ('Timeout', 2, 10, 15, 'EqualityOperator', 'n >= 2'); recheck = {'src/a.ts': [('Timeout', 2, 10, 15, 'EqualityOperator', 'n >= 2')]}"
expect "a timeout again needs a timeout record" 3 "timed out again on the longer recheck" --mode release --recheck "$P/reports/mutation/recheck.json" "$P"
record timeout "The mutated loop never ends: checked" > "$P/mutation/mutant-record.txt"
expect "and with it: PASS" 0 "Recorded: 1 \(equivalent 0, timeout 1" --mode release --recheck "$P/reports/mutation/recheck.json" "$P"
fixture "$P" "mutants['src/a.ts'][0] = ('Timeout', 2, 10, 15, 'EqualityOperator', 'n >= 2'); recheck = {'src/a.ts': [('Survived', 2, 10, 15, 'EqualityOperator', 'n >= 2')]}"
expect "a timeout that survived the recheck is a survivor" 3 "Timeout, survived the longer recheck" --mode release --recheck "$P/reports/mutation/recheck.json" "$P"
fixture "$P" "mutants['src/a.ts'][0] = ('RuntimeError', 2, 10, 15, 'EqualityOperator', 'n >= 2')"
expect "a runtime error needs a not-viable record" 3 "\| not-viable \|" --mode release "$P"

fixture "$P" "mutants['src/a.ts'][0] = ('Ignored', 2, 10, 15, 'EqualityOperator', 'n >= 2')"
expect "an Ignored mutant without an exclusion: INVALID" 2 "is Ignored .* with no approved exclusion" --mode release "$P"
fixture "$P" "files['src/a.ts'] = '// Stryker disable next-line EqualityOperator: same result\n' + files['src/a.ts']; mutants['src/a.ts'][0] = ('Ignored', 3, 10, 15, 'EqualityOperator', 'n >= 2')"
expect "a Stryker disable comment without approval: INVALID" 2 "has a .Stryker disable. comment with no approved exclusion" --mode release "$P"
FP="$(python3 -I -c 'import hashlib; print(hashlib.sha256(b"// Stryker disable next-line EqualityOperator: same result").hexdigest()[:12])')"
printf 'src/a.ts | lines %s | approved 2026-11-29 | Both sides give the same result for every input here\n' "$FP" > "$P/mutation/exclusions.txt"
expect "the same comment approved: PASS, listed" 0 "Approved .Stryker disable. lines: src/a.ts:1" --mode release "$P"
printf 'src/a.ts | lines %s | pending | Both sides give the same result for every input here\n' "$FP" > "$P/mutation/exclusions.txt"
expect "a pending exclusion: INVALID" 2 "exclusion not approved or malformed" --mode release "$P"
fixture "$P" "config['ignoreStatic'] = True"
expect "ignoreStatic without a setting exclusion: INVALID" 2 "ignoreStatic setting hides mutants" --mode release "$P"
printf 'ignoreStatic | setting | approved 2026-11-29 | Static constants are asserted by the config test\n' > "$P/mutation/exclusions.txt"
expect "ignoreStatic approved as a setting: PASS" 0 "setting ignoreStatic \(approved\)" --mode release "$P"

fixture "$P" "disk_extra['src/b.ts'] = 'export const twice = (n: number) => n * 2;\n'"
expect "a product file missing from a release run: INVALID" 2 "src/b.ts is not in the report" --mode release "$P"
expect "a scheduled run lists it as not in this run" 0 "Not in this run: src/b.ts" --mode scheduled "$P"
printf 'src/b.ts | file | approved 2026-11-29 | Adapter for a library the browser journey checks\n' > "$P/mutation/exclusions.txt"
expect "with an approved file exclusion: PASS" 0 "Approved exclusions: src/b.ts" --mode release "$P"
fixture "$P" "config['incremental'] = True"
expect "an incremental release run: INVALID" 2 "this run was incremental" --mode release "$P"
fixture "$P" "mutants['src/a.ts'][0] = ('Pending', 2, 10, 15, 'EqualityOperator', 'n >= 2')"
expect "a Pending mutant: INVALID" 2 "is Pending" --mode release "$P"
expect "a scheduled INVALID still exits 2" 2 "INVALID" --mode scheduled "$P"
fixture "$P" "mutants['src/a.ts'][0] = ('Mystery', 2, 10, 15, 'EqualityOperator', 'n >= 2')"
expect "an unknown status: INVALID" 2 "does not know" --mode release "$P"
fixture "$P" ""
printf 'export function fee(n: number): number { return n; }\n' > "$P/src/a.ts"
expect "a report of other code: INVALID" 2 "report is of other code" --mode release "$P"
fixture "$P" "files['src/a.test.ts'] = 'it(1)\n'; mutants['src/a.test.ts'] = [('Killed', 1, 1, 3, 'StringLiteral', '\"\"')]"
expect "a mutated test file: INVALID" 2 "must not be mutated" --mode release "$P"
fixture "$P" "mutants = {}"
expect "no mutants in a release run: INVALID" 2 "src/a.ts is not in the report" --mode release "$P"
fixture "$P" ""; rm "$P/reports/mutation/mutation.json"
expect "no report: INVALID" 2 "mutation report is missing" --mode release "$P"
expect "no mode: INVALID" 2 "--mode must be release or scheduled" "$P"

if [[ $FAILURES -eq 0 ]]; then echo "PASS: check-react-mutation"; else echo "FAIL: $FAILURES case(s)"; exit 1; fi
