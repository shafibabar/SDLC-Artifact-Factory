#!/bin/bash
# check-react-coverage.sh [--coverage-dir <dir>] [--source <dir>]
#                         [--exclusions <file>] [--waiver <file>] [<project-dir>]
#
# Line and branch gate for a React + TypeScript product (decision D048 A): every
# file under <source> (default src) at 100% of lines and of branches, counted
# from Vitest's v8 coverage, never from its printed percentages or thresholds.
# Reads, from <coverage-dir> (default <project-dir>/coverage), what one full run
#   vitest run --coverage --reporter=default --reporter=json
#              --outputFile.json=coverage/test-results.json
# wrote: coverage-final.json (the json reporter; required), coverage-summary.json
# (json-summary; when present its counts must agree) and test-results.json.
#
# Left out and listed on every run: test files, *.d.ts, test support (src/test/,
# any __mocks__/ or __fixtures__/ folder: a class approved once by the product
# owner), files whose leading comments carry a generated-code marker ("@generated",
# or "generated" with "DO NOT EDIT"), and approved entries of --exclusions
# (default <project-dir>/coverage-exclusions.txt when present):
#   <path> | file | approved YYYY-MM-DD | <reason>
#   <path> | lines <fingerprint> | approved YYYY-MM-DD | <reason>
# "lines" approves the coverage-ignore comments (v8, c8 or istanbul ignore) of one
# file; the fingerprint is printed here and changes when those lines change.
#
# Verdicts (a non-zero exit blocks the build):
#   PASS           every file: every line run, every branch taken        exit 0
#                  (or a gap above 90% on each failing measure, with a
#                  waiver row for this source id and these counts)     exit 0
#   FAIL           a measure at 90% or below (no waiver possible), or    exit 1
#                  product code imports test support
#   INVALID        no result: missing, empty, stale or disagreeing report;
#                  failed, partial or empty test run; a file under src not
#                  measured; an unapproved exclusion or ignore comment  exit 2
#   WAIVER-NEEDED  under 100%, every failing measure above 90%, no       exit 3
#                  matching waiver row
# Waiver rows (--waiver, a Markdown table |Measure|Language|Run|Measured|Product
# owner comments|Reviewed on|): `line coverage` or `branch coverage`, language
# typescript, the source id printed below in Run, <covered>/<total> as printed.
set -uo pipefail
exec python3 -I - "$@" <<'PY'
import datetime, hashlib, json, os, re, sys

def invalid(message):
    print(f"INVALID: {message}")
    print("Verdict: INVALID (no result: nothing can be waived. Change the run or the code so it "
          "can be measured, or list an exclusion for the product owner's approval.)")
    sys.exit(2)

args, opts, root = sys.argv[1:], {"--coverage-dir": "", "--source": "src", "--exclusions": "", "--waiver": ""}, None
while args:
    a = args.pop(0)
    if a in opts and args:
        opts[a] = args.pop(0)
    elif a.startswith("-") or root is not None:
        invalid(f"unknown or incomplete argument: {a}")
    else:
        root = a
root = os.path.realpath(root or ".")
src = os.path.realpath(os.path.join(root, opts["--source"]))
if not os.path.isdir(src) or not src.startswith(root + os.sep):
    invalid(f"--source must be a folder inside the project: {opts['--source']}")
cov = os.path.realpath(opts["--coverage-dir"] or os.path.join(root, "coverage"))
if not opts["--exclusions"] and os.path.isfile(os.path.join(root, "coverage-exclusions.txt")):
    opts["--exclusions"] = os.path.join(root, "coverage-exclusions.txt")

def load(name, required=True):
    path = os.path.join(cov, name)
    if not os.path.isfile(path):
        if required:
            invalid(f"{name} is missing from {cov} (run the full coverage command)")
        return None, path
    try:
        return json.load(open(path, encoding="utf-8")), path
    except (OSError, ValueError) as exc:
        invalid(f"{name} cannot be read: {exc}")

final, final_path = load("coverage-final.json")
summary, _ = load("coverage-summary.json", required=False)
results, _ = load("test-results.json")
if not isinstance(final, dict) or not isinstance(results, dict):
    invalid("a report is not a JSON object")

CODE = (".ts", ".tsx", ".js", ".jsx", ".mts", ".cts", ".mjs", ".cjs")
def rel(path):
    return os.path.relpath(path, root).replace(os.sep, "/")
def is_test(r):
    return bool(re.search(r"\.(test|spec)\.[cm]?[jt]sx?$", r)) or "/__tests__/" in f"/{r}"
def is_support(r):
    parts = r.split("/")
    src_rel = rel(src).split("/")
    return parts[:len(src_rel) + 1] == src_rel + ["test"] or bool({"__mocks__", "__fixtures__"} & set(parts[:-1]))
GENERATED = re.compile(r"@generated|generated.*do not edit|do not edit.*generated", re.I)
def generated(text):
    for line in text.splitlines():
        s = line.strip()
        if not s:
            continue
        if not s.startswith(("//", "/*", "*")):
            return False
        if GENERATED.search(s):
            return True
    return False

files = []
for d, dirs, names in os.walk(src):
    dirs[:] = sorted(x for x in dirs if x != "node_modules" and not x.startswith("."))
    files += [os.path.join(d, n) for n in sorted(names)]
code = [f for f in files if f.endswith(CODE) and not f.endswith(".d.ts")]
tests = [f for f in code if is_test(rel(f))]

# --- the test run --------------------------------------------------------------------
if results.get("numFailedTests", 1) or results.get("success") is not True:
    invalid(f"{results.get('numFailedTests', '?')} test(s) failed or the run did not succeed: a failed run gives no coverage result")
total_tests = int(results.get("numTotalTests", 0))
skipped = int(results.get("numPendingTests", 0)) + int(results.get("numTodoTests", 0))
if total_tests - skipped <= 0:
    invalid("no test ran")
ran_files = {os.path.realpath(t.get("name", "")) for t in results.get("testResults", [])}
not_run = [rel(t) for t in tests if os.path.realpath(t) not in ran_files]
if not_run:
    invalid("test files the run did not include (a partial run gives no verdict): " + ", ".join(not_run))

# --- exclusions ----------------------------------------------------------------------
approved_files, approved_lines = {}, {}
if opts["--exclusions"]:
    try:
        lines = open(opts["--exclusions"], encoding="utf-8").read().splitlines()
    except OSError as exc:
        invalid(f"cannot read exclusions: {exc}")
    for line in lines:
        if not line.strip() or line.lstrip().startswith("#"):
            continue
        p = [x.strip() for x in line.split("|")]
        ok = len(p) == 4 and p[0] and len(p[3]) >= 10 and re.fullmatch(r"file|lines [0-9a-f]{12}", p[1]) \
            and re.fullmatch(r"approved \d{4}-\d{2}-\d{2}", p[2])
        if ok:
            try:
                datetime.date.fromisoformat(p[2][9:])
            except ValueError:
                ok = False
        if not ok:
            invalid(f"exclusion not approved or malformed (<path> | file|lines <fingerprint> | approved YYYY-MM-DD | <reason>): {line}")
        if p[1] == "file":
            approved_files[p[0]] = p[3]
        else:
            approved_lines[(p[0], p[1][6:])] = p[3]

# --- what is measured ----------------------------------------------------------------
measured = {os.path.realpath(k): v for k, v in final.items()}
newest = max([os.path.getmtime(f) for f in code] or [0])
if newest > os.path.getmtime(final_path):
    invalid("the report is older than the code under src: run the coverage command again")
IGNORE = re.compile(r"(/[*/]|^\s*\*).*\b(v8|c8|istanbul)\s+ignore\b")
SPEC = re.compile(r"""(?:\bfrom\s*|\bimport\s*\(?\s*|\brequire\s*\(\s*)["'](\.{1,2}/[^"']+)["']""")
left_out, support, hidden, guard, unmeasured, rows = [], [], [], [], [], []
for f in code:
    r = rel(f)
    if is_test(r):
        continue
    if is_support(r):
        support.append(r)
        continue
    text = open(f, encoding="utf-8", errors="replace").read()
    for spec in SPEC.findall(text):
        target = rel(os.path.normpath(os.path.join(os.path.dirname(f), spec)))
        if is_support(target + "/x") or is_support(target):
            guard.append(f"{r} imports {spec}")
    if r in approved_files:
        left_out.append(f"{r}: approved file: {approved_files[r]}")
        continue
    if generated(text):
        left_out.append(f"{r}: generated-code marker")
        continue
    marks = [(n, l.strip()) for n, l in enumerate(text.splitlines(), 1) if IGNORE.search(l)]
    if marks:
        mark = hashlib.sha256("\n".join(t for _, t in marks).encode()).hexdigest()[:12]
        where = ", ".join(str(n) for n, _ in marks)
        if (r, mark) in approved_lines:
            left_out.append(f"{r}: approved ignore comments on lines {where}: {approved_lines[(r, mark)]}")
        else:
            hidden.append(f"{r} lines {where}; entry to propose: {r} | lines {mark} | pending | <reason>")
    entry = measured.get(os.path.realpath(f))
    if entry is None:
        unmeasured.append(r)
        continue
    line_hits = {}
    for key, loc in entry.get("statementMap", {}).items():
        n = loc["start"]["line"]
        line_hits[n] = max(line_hits.get(n, 0), entry.get("s", {}).get(key, 0))
    arms = [(entry["branchMap"].get(k, {}).get("line", "?"), i, c)
            for k, counts in entry.get("b", {}).items() for i, c in enumerate(counts)]
    lt, lc = len(line_hits), sum(1 for c in line_hits.values() if c > 0)
    bt, bc = len(arms), sum(1 for _, _, c in arms if c > 0)
    rows.append((r, lc, lt, bc, bt, sorted(n for n, c in line_hits.items() if c == 0),
                 [f"line {n} arm {i + 1}" for n, i, c in arms if c == 0]))
    if summary is not None:
        s = {os.path.realpath(k): v for k, v in summary.items()}.get(os.path.realpath(f))
        want = (s or {}).get("lines", {}), (s or {}).get("branches", {})
        if s is None or (want[0].get("covered"), want[0].get("total"), want[1].get("covered"),
                         want[1].get("total")) != (lc, lt, bc, bt):
            invalid(f"coverage-summary.json disagrees with coverage-final.json for {r} (two different runs?)")

if guard:
    for g in guard:
        print(f"Test support imported by product code: {g}")
    print("Verdict: FAIL (test support is left out of the gate only while no shipped code uses it; "
          "move that code out of the test-support folder. No waiver covers this.)")
    sys.exit(1)
if unmeasured:
    invalid("files under src the report does not contain (set coverage.include to all of src, or list "
            "them for approval): " + ", ".join(unmeasured))
if hidden:
    for h in hidden:
        print(f"Unapproved coverage-ignore comment: {h}")
    invalid("lines are hidden from coverage without the product owner's approval")
if summary is not None and not isinstance(summary.get("total", {}).get("lines", {}).get("pct"), (int, float)):
    invalid("coverage-summary.json shows a non-numeric total (\"Unknown\"): nothing was measured")

ident = hashlib.sha256()
for f in files + sorted(os.path.join(root, n) for n in os.listdir(root) if n.startswith("vitest.config.")):
    ident.update(rel(f).encode() + b"\0" + open(f, "rb").read() + b"\0")
source_id = ident.hexdigest()[:12]
LC, LT = sum(x[1] for x in rows), sum(x[2] for x in rows)
BC, BT = sum(x[3] for x in rows), sum(x[4] for x in rows)
print(f"React coverage check (D048 A), source id {source_id}")
print(f"Tests: {total_tests - skipped} ran, {skipped} skipped or todo (reported, not blocking)")
print(f"Test support (approved class, not measured): {', '.join(support) if support else 'none'}")
print(f"Left out: {'; '.join(left_out) if left_out else 'none'}")
for r, lc, lt, bc, bt, ml, mb in rows:
    if lc < lt or bc < bt:
        print(f"  {r}: lines {lc}/{lt}" + (f" (not run: {', '.join(map(str, ml))})" if ml else "")
              + f"; branches {bc}/{bt}" + (f" (not taken: {', '.join(mb)})" if mb else ""))
print(f"Line coverage: {LC}/{LT} lines")
print(f"Branch coverage: {BC}/{BT} branches")
if LT == 0:
    invalid("no line was measured")
gaps = [(m, c, t) for m, c, t in (("line coverage", LC, LT), ("branch coverage", BC, BT)) if c < t]
if not gaps:
    print("Verdict: PASS (every file: every line run and every branch taken)")
    sys.exit(0)
if any(c * 10 <= t * 9 for _, c, t in gaps):
    for m, c, t in gaps:
        print(f"{m}: {c}/{t}: " + ("90% or below: no waiver." if c * 10 <= t * 9 else "above 90%."))
    print("Verdict: FAIL (a measure at 90% or below cannot be waived; the target stays 100%)")
    sys.exit(1)
waived = {}
if opts["--waiver"]:
    try:
        wlines = open(opts["--waiver"], encoding="utf-8").read().splitlines()
    except OSError as exc:
        invalid(f"cannot read waiver file: {exc}")
    for l in wlines:
        cells = [c.strip() for c in l.strip().strip("|").split("|")]
        if len(cells) != 6 or cells[1].lower() != "typescript" or cells[0].lower() not in ("line coverage", "branch coverage"):
            continue
        want = {m: f"{c}/{t}" for m, c, t in gaps}
        ok = (cells[0].lower() in want and source_id in cells[2] and re.sub(r"\s", "", cells[3]) == want[cells[0].lower()]
              and len(cells[4]) >= 10 and cells[4].lower() not in ("none", "n/a", "pending", "ok"))
        try:
            datetime.date.fromisoformat(cells[5])
        except ValueError:
            ok = False
        if ok:
            waived[cells[0].lower()] = cells[5]
        else:
            print(f"Waiver row not accepted (it must name source id {source_id}, the counts as printed, "
                  f"the product owner's comments and a review date): {l.strip()}")
if all(m in waived for m, _, _ in gaps):
    print(f"Verdict: PASS (waived by the product owner: {', '.join(f'{m} on {d}' for m, d in sorted(waived.items()))}; the target stays 100%)")
    sys.exit(0)
for m, c, t in gaps:
    if m not in waived:
        print(f"More than 90%: the product owner may waive {m} after reviewing the gap; add the row "
              f"| {m} | typescript | source {source_id} | {c}/{t} | <comments> | <YYYY-MM-DD> |")
print("Verdict: WAIVER-NEEDED (blocks until the product owner reviews and waives, or the gap is tested)")
sys.exit(3)
PY
