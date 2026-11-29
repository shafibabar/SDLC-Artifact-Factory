#!/bin/bash
# check-react-mutation.sh --mode release|scheduled [--report <json>] [--recheck <json>]
#                         [--record <file>] [--exclusions <file>] [--waiver <file>]
#                         [--source <dir>] [<project-dir>]
#
# The verdict on one StrykerJS run, by decision D048 B (never by Stryker's mutation
# score, thresholds or exit code): every planted mutant is killed by a test, or
# recorded individually with the reason it cannot be. Reads the JSON report
# (default <project-dir>/reports/mutation/mutation.json; the `json` reporter) and,
# with --recheck, the report of rerunning the timed-out mutants with a longer limit.
#
# Each mutant (Stryker status) is one of:
#   killed      Killed; Timeout that the recheck report shows Killed
#   recordable  Survived (or Timeout that survived the recheck): kill it with a test,
#               or record it `equivalent` when no input can tell it apart;
#               Timeout (again, or never rechecked): record `timeout` after checking;
#               CompileError, RuntimeError: record `not-viable` after checking.
#               A record counts only when it matches.
#   uncaught    NoCoverage: no test reaches it. Never recordable: write the test,
#               or list an approved exclusion.
#   left out    Ignored, only behind an approved exclusion (below).
#   no result   Pending or an unknown status: INVALID.
# Record lines (--record, default mutation/mutant-record.txt when present):
#   <file>:<line>:<column> <Mutator> | equivalent|timeout|not-viable | <fingerprint> | <reason> | <who> <YYYY-MM-DD>
# The fingerprint (printed here for each unrecorded mutant) hashes the file, the
# mutator, the original code and the replacement, so a record follows a moved line
# and lapses when that code changes. A record line that matches no planted mutant
# fails the run and cannot be waived.
# Exclusions (--exclusions, default mutation/exclusions.txt when present):
#   <path> | file|folder|lines <fingerprint>|setting | approved YYYY-MM-DD | <reason>
# A `// Stryker disable` comment needs a `lines` entry (fingerprint of the comment
# line, printed here); `ignoreStatic`, `mutator.excludedMutations` and `ignorers`
# need a `setting` entry; a product file under <source> (default src) missing from
# a release run needs a file or folder entry. Test support (src/test/, __mocks__/,
# __fixtures__/), test files, *.d.ts, generated files and files with only types are
# never mutated and are listed.
#
# Result = (killed + recorded) / planted, as counts. Verdicts:
#   PASS           every planted mutant killed or recorded            exit 0
#   WAIVER-NEEDED  more than 90% and under 100%, no matching waiver    exit 3
#                  (with a waiver row for this source id and counts: PASS, waived)
#   FAIL           90% or below, or a stale or wrong record line       exit 1
#   INVALID        missing, unreadable or stale report; a release run that was
#                  not full; Pending; hidden code without approval; a malformed
#                  record or exclusion                                  exit 2
# Waiver row (--waiver, Markdown table |Measure|Language|Run|Measured|Product owner
# comments|Reviewed on|): `| mutation | typescript | source <id> | <caught>/<planted> | ...`.
# --mode scheduled reports only: PASS, FAIL and WAIVER-NEEDED exit 0, INVALID 2,
# and no waiver is applied.
set -uo pipefail
exec python3 -I - "$@" <<'PY'
import datetime, hashlib, json, os, re, sys

def invalid(message):
    print(f"INVALID: {message}")
    print("Verdict: INVALID (nothing is judged; fix the run and run again)")
    sys.exit(2)

args = sys.argv[1:]
opts = {"--mode": "", "--report": "", "--recheck": "", "--record": "", "--exclusions": "", "--waiver": "", "--source": "src"}
root = None
while args:
    a = args.pop(0)
    if a in opts and args:
        opts[a] = args.pop(0)
    elif a.startswith("-") or root is not None:
        invalid(f"unknown or incomplete argument: {a}")
    else:
        root = a
mode = opts["--mode"]
if mode not in ("release", "scheduled"):
    invalid("--mode must be release or scheduled")
root = os.path.realpath(root or ".")
src_dir = os.path.realpath(os.path.join(root, opts["--source"]))
if not os.path.isdir(src_dir):
    invalid(f"no source folder {opts['--source']} in {root}")
for key, default in (("--record", "mutation/mutant-record.txt"), ("--exclusions", "mutation/exclusions.txt")):
    if not opts[key] and os.path.isfile(os.path.join(root, default)):
        opts[key] = os.path.join(root, default)

def load(path, what):
    try:
        data = json.load(open(path, encoding="utf-8"))
    except OSError:
        invalid(f"{what} is missing: {path}")
    except ValueError as exc:
        invalid(f"{what} is not JSON: {exc}")
    if not isinstance(data, dict) or not isinstance(data.get("files"), dict) or "schemaVersion" not in data:
        invalid(f"{what} is not a StrykerJS mutation report (schemaVersion, files)")
    return data

report = load(opts["--report"] or os.path.join(root, "reports/mutation/mutation.json"), "the mutation report")
recheck = load(opts["--recheck"], "the recheck report") if opts["--recheck"] else None
config = report.get("config") or {}

def rel(path):
    return os.path.relpath(path, root).replace(os.sep, "/")
src_rel = rel(src_dir)
def is_test(r):
    return bool(re.search(r"\.(test|spec)\.[cm]?[jt]sx?$", r)) or "/__tests__/" in f"/{r}"
def is_support(r):
    parts = r.split("/")
    return parts[:len(src_rel.split("/")) + 1] == src_rel.split("/") + ["test"] or bool({"__mocks__", "__fixtures__"} & set(parts[:-1]))
GENERATED = re.compile(r"@generated|generated.*do not edit|do not edit.*generated", re.I)
def generated(text):
    for line in text.splitlines():
        s = line.strip()
        if s and not s.startswith(("//", "/*", "*")):
            return False
        if s and GENERATED.search(s):
            return True
    return False
def types_only(text):
    """True when every top-level statement is a type, an interface, a declare or an import/export of types."""
    body = re.sub(r"/\*.*?\*/", "", text, flags=re.S)
    body = re.sub(r"//[^\n]*", "", body)
    depth = 0
    for line in body.splitlines():
        s = line.strip()
        if not s:
            continue
        if depth == 0 and not re.match(r"(export\s+)?(declare\s|type\s|interface\s)|import\s+type\s|export\s+type\s|"
                                       r"export\s*\{\s*\}|[|&=>})\]]", s):
            return False
        depth = max(0, depth + s.count("{") + s.count("(") + s.count("[") - s.count("}") - s.count(")") - s.count("]"))
    return True

def read(path):
    return open(path, encoding="utf-8", errors="replace").read()

# --- the code and what the report covers ---------------------------------------------
CODE = (".ts", ".tsx", ".js", ".jsx", ".mts", ".cts", ".mjs", ".cjs")
disk = []
for d, dirs, names in os.walk(src_dir):
    dirs[:] = sorted(x for x in dirs if x != "node_modules" and not x.startswith("."))
    disk += [os.path.join(d, n) for n in sorted(names)]
product, support, generated_files, type_files = [], [], [], []
for f in disk:
    r = rel(f)
    if not f.endswith(CODE) or f.endswith(".d.ts") or is_test(r):
        continue
    if is_support(r):
        support.append(r)
        continue
    text = read(f)
    if generated(text):
        generated_files.append(r)
    elif types_only(text):
        type_files.append(r)
    else:
        product.append(r)
for r, entry in report["files"].items():
    path = os.path.join(root, r)
    if not os.path.isfile(path) or read(path) != entry.get("source", ""):
        invalid(f"the report is of other code: {r} differs from the file on disk (run StrykerJS again)")
if mode == "release" and config.get("incremental"):
    invalid("a release run covers everything from scratch; this run was incremental")

# --- exclusions ------------------------------------------------------------------------
approved, lines_ok, settings_ok = [], set(), set()
if opts["--exclusions"]:
    for l in read(opts["--exclusions"]).splitlines():
        if not l.strip() or l.lstrip().startswith("#"):
            continue
        p = [x.strip() for x in l.split("|")]
        ok = (len(p) == 4 and p[0] and len(p[3]) >= 10 and re.fullmatch(r"file|folder|setting|lines [0-9a-f]{12}", p[1])
              and re.fullmatch(r"approved \d{4}-\d{2}-\d{2}", p[2]))
        if ok:
            try:
                datetime.date.fromisoformat(p[2][9:])
            except ValueError:
                ok = False
        if not ok:
            invalid(f"exclusion not approved or malformed (<path> | file|folder|lines <fingerprint>|setting | approved YYYY-MM-DD | <reason>): {l}")
        if p[1] == "setting":
            settings_ok.add(p[0])
        elif p[1].startswith("lines"):
            lines_ok.add((p[0], p[1][6:]))
        else:
            approved.append((p[0].rstrip("/") + ("/" if p[1] == "folder" else ""), p[3]))
def excluded(r):
    for where, reason in approved:
        if r == where or (where.endswith("/") and r.startswith(where)):
            return f"{where}: {reason}"
    return None
def line_fp(text):
    return hashlib.sha256(text.strip().encode()).hexdigest()[:12]

hidden, left_out, disabled_ok = [], [], {}
for setting, on in (("ignoreStatic", bool(config.get("ignoreStatic"))),
                    ("mutator.excludedMutations", bool((config.get("mutator") or {}).get("excludedMutations"))),
                    ("ignorers", bool(config.get("ignorers")))):
    if on and setting not in settings_ok:
        hidden.append(f"the {setting} setting hides mutants; to propose: {setting} | setting | pending | <reason>")
    elif on:
        left_out.append(f"setting {setting} (approved)")
for r in product:
    for n, text in enumerate(read(os.path.join(root, r)).splitlines(), 1):
        if re.search(r"Stryker\s+disable", text):
            fp = line_fp(text)
            if (r, fp) in lines_ok:
                disabled_ok.setdefault(r, []).append(n)
            else:
                hidden.append(f"{r}:{n} has a `Stryker disable` comment with no approved exclusion; "
                              f"to propose: {r} | lines {fp} | pending | <reason>")
in_run = set(report["files"])
not_in_run = []
for r in product:
    if r in in_run:
        continue
    hit = excluded(r)
    if hit:
        left_out.append(hit)
    elif mode == "release":
        hidden.append(f"{r} is not in the report (left out of `mutate`?), with no approved exclusion; "
                      f"to propose: {r} | file | pending | <reason>")
    else:
        not_in_run.append(r)

# --- the record ------------------------------------------------------------------------
KINDS = ("equivalent", "timeout", "not-viable")
records = []
if opts["--record"]:
    for n, l in enumerate(read(opts["--record"]).splitlines(), 1):
        if not l.strip() or l.lstrip().startswith("#"):
            continue
        p = [x.strip() for x in l.split("|")]
        who = re.fullmatch(r"(.+) (\d{4}-\d{2}-\d{2})", p[4]) if len(p) == 5 else None
        name = re.fullmatch(r"(\S+):(\d+):(\d+) (\w+)", p[0]) if p else None
        if len(p) != 5 or not name or p[1] not in KINDS or not re.fullmatch(r"[0-9a-f]{12}", p[2]) or not who:
            invalid(f"record line {n} malformed (<file>:<line>:<column> <Mutator> | {'|'.join(KINDS)} | <fingerprint> | <reason> | <who> <YYYY-MM-DD>): {l}")
        if len(p[3]) < 10 or p[3].lower().startswith(("<", "todo", "tbd", "equivalent", "n/a", "none")):
            invalid(f"record line {n} gives no reason: {l}")
        records.append({"n": n, "name": p[0], "file": name.group(1), "kind": p[1], "fp": p[2], "reason": p[3], "used": False})

def span(source, loc):
    lines = source.split("\n")
    s, e = loc["start"], loc["end"]
    if s["line"] == e["line"]:
        return lines[s["line"] - 1][s["column"] - 1:e["column"] - 1]
    parts = [lines[s["line"] - 1][s["column"] - 1:]] + lines[s["line"]:e["line"] - 1] + [lines[e["line"] - 1][:e["column"] - 1]]
    return "\n".join(parts)
def fingerprint(r, m, source):
    text = "\0".join((r, m.get("mutatorName", ""), span(source, m["location"]), m.get("replacement", "")))
    return hashlib.sha256(text.encode()).hexdigest()[:12]
def label(r, m):
    return f"{r}:{m['location']['start']['line']}:{m['location']['start']['column']} {m.get('mutatorName', '?')}"

again = {}
if recheck:
    for r, entry in recheck["files"].items():
        for m in entry.get("mutants", []):
            again[(r, fingerprint(r, m, entry.get("source", "")))] = m.get("status")

planted, killed, uncaught, recorded_rows, renamed, wrong_kind = 0, 0, [], [], [], []
recorded = {k: 0 for k in KINDS}
tool = {"detected": 0, "valid": 0}
for r in sorted(report["files"]):
    entry = report["files"][r]
    if is_test(r) or is_support(r):
        invalid(f"{r} is a test or test-support file and must not be mutated (add it to the `mutate` negations)")
    hit = excluded(r)
    for m in entry.get("mutants", []):
        status = m.get("status")
        if status in ("Killed", "Timeout"):
            tool["detected"] += 1
        if status in ("Killed", "Timeout", "Survived", "NoCoverage"):
            tool["valid"] += 1
        if status == "Ignored":
            if not (hit or disabled_ok.get(r) or settings_ok):
                hidden.append(f"{label(r, m)} is Ignored ({(m.get('statusReason') or 'no reason').splitlines()[0][:80]}) with no approved exclusion")
            continue
        if hit:
            continue
        if status == "Pending":
            invalid(f"{label(r, m)} is Pending: the run did not finish")
        if status not in ("Killed", "Survived", "Timeout", "NoCoverage", "CompileError", "RuntimeError"):
            invalid(f"{label(r, m)} has a status this script does not know: {status}")
        planted += 1
        fp = fingerprint(r, m, entry.get("source", ""))
        why = status
        if status == "Killed":
            killed += 1
            continue
        if status == "NoCoverage":
            uncaught.append((label(r, m), "NoCoverage", "not covered", None))
            continue
        if status == "Timeout":
            later = again.get((r, fp))
            if later == "Killed":
                killed += 1
                continue
            kind, why = ("equivalent", "Timeout, survived the longer recheck") if later == "Survived" else \
                ("timeout", "Timeout, timed out again on the longer recheck" if later == "Timeout" else "Timeout, not rechecked")
        elif status == "Survived":
            kind = "equivalent"
        else:
            kind = "not-viable"
        hits = [x for x in records if not x["used"] and x["file"] == r and x["fp"] == fp]
        same = [x for x in hits if x["name"] == label(r, m)]
        rec = same[0] if same else (hits[0] if len(hits) == 1 else None)
        if rec:
            rec["used"] = True
            if rec["kind"] != kind:
                wrong_kind.append(f"record line {rec['n']} says {rec['kind']}, the mutant is {why}: {kind}")
                rec = None
        if rec:
            recorded[kind] += 1
            recorded_rows.append(f"{label(r, m)} | {kind} | {rec['reason']}")
            if rec["name"] != label(r, m):
                renamed.append(f"record line {rec['n']}: {rec['name']} is now {label(r, m)}")
            continue
        row = (label(r, m), why, kind,
               f"{label(r, m)} | {kind} | {fp} | <the reason, after checking> | <who> {datetime.date.today().isoformat()}")
        if status == "Timeout" and r and (r, fp) not in again:
            s, e = m["location"]["start"], m["location"]["end"]
            row += (f"{r}:{s['line']}-{e['line']}",)  # whole lines: Stryker's range columns count from 0
        uncaught.append(row)

if hidden:
    for h in hidden:
        print(f"Hidden from mutation: {h}")
    invalid("code is left out of mutation without the product owner's approval")
stale = [x for x in records if not x["used"] and (mode == "release" or x["file"] in in_run)]  # a scheduled run sees only some files

ident = hashlib.sha256()
cfgs = sorted(n for n in os.listdir(root) if n.startswith("stryker.") or n.startswith("vitest.config."))
for f in disk + [os.path.join(root, n) for n in cfgs] + [p for p in (opts["--record"], opts["--exclusions"]) if p]:
    ident.update(rel(f).encode() + b"\0" + open(f, "rb").read() + b"\0")
source_id = ident.hexdigest()[:12]
caught = killed + sum(recorded.values())
fw = report.get("framework") or {}
print(f"React mutation check (D048 B): {mode} run, source id {source_id}, {fw.get('name', 'StrykerJS')} {fw.get('version', '?')}")
if mode == "scheduled":
    print("Report only: blocks nothing." + (f" Not in this run: {', '.join(not_in_run)}." if not_in_run else " Whole project."))
print(f"Planted: {planted}")
print(f"Killed by a test: {killed}")
print(f"Recorded: {sum(recorded.values())} (equivalent {recorded['equivalent']}, timeout {recorded['timeout']}, not-viable {recorded['not-viable']})")
for row in recorded_rows:
    print(f"  {row}")
print(f"Not caught: {len(uncaught)}")
ACTION = {"not covered": "no test reaches it: write one (never recordable), or list an approved exclusion",
          "equivalent": "write the test that kills it; record it as equivalent only if no input can tell it apart",
          "timeout": "recheck it with a longer limit (--recheck); record it only once you have checked that it never finishes",
          "not-viable": "check that the mutated code cannot run, then record it"}
for u in uncaught:
    print(f"  {u[0]}: {u[1]}; {ACTION[u[2]]}")
for title, items in (("Test support (approved class, never mutated)", support), ("Generated code (left out)", generated_files),
                     ("Type-only files (nothing to mutate)", type_files), ("Approved exclusions", left_out),
                     ("Approved `Stryker disable` lines", [f"{k}:{','.join(map(str, v))}" for k, v in sorted(disabled_ok.items())])):
    print(f"{title}: {', '.join(items) if items else 'none'}")
for note in renamed:
    print(f"Moved: {note}; update the record")
problems = wrong_kind + [f"record line {x['n']} matches no planted mutant ({x['name']}, fingerprint {x['fp']}): "
                         "the code changed or a test now kills it; re-check it or remove it" for x in stale]
for p in problems:
    print(f"Stale record: {p}")
score = f"{100 * tool['detected'] / tool['valid']:.2f}%" if tool["valid"] else "n/a"
print(f"StrykerJS's own score (not the verdict; it counts timeouts as detected and leaves errors and ignored mutants out): {score}")
print(f"Result: {caught}/{planted} caught (killed {killed} + recorded {sum(recorded.values())})")
if planted == 0 and mode == "release":
    invalid("no mutant was planted outside approved exclusions")
if caught == planted and not problems:
    verdict, code = "PASS", 0
elif caught * 10 > planted * 9 and caught < planted and not problems:
    verdict, code = "WAIVER-NEEDED", 3
    if mode == "release" and opts["--waiver"]:
        for l in read(opts["--waiver"]).splitlines():
            cells = [c.strip() for c in l.strip().strip("|").split("|")]
            if len(cells) != 6 or cells[0].lower() != "mutation" or cells[1].lower() != "typescript":
                continue
            ok = (source_id in cells[2] and re.sub(r"\s", "", cells[3]) == f"{caught}/{planted}"
                  and len(cells[4]) >= 10 and cells[4].lower() not in ("none", "n/a", "pending", "ok"))
            try:
                datetime.date.fromisoformat(cells[5])
            except ValueError:
                ok = False
            if ok:
                verdict, code = f"PASS (waived by the product owner on {cells[5]}; the target stays 100%)", 0
                break
            print(f"Waiver row not accepted (it must name source id {source_id}, {caught}/{planted}, "
                  f"the product owner's comments and a review date): {l.strip()}")
else:
    verdict, code = "FAIL", 1
    if problems:
        print("A stale or wrong record line fails the run whatever the counts; it cannot be waived.")
    elif caught * 10 <= planted * 9:
        print("90% or below: no waiver is possible.")
if code == 3 and mode == "release":
    print(f"More than 90%: the product owner may waive the remaining {planted - caught} after reviewing each one; add the row "
          f"| mutation | typescript | source {source_id} | {caught}/{planted} | <comments> | <YYYY-MM-DD> |")
if code == 3 and mode == "scheduled":
    print("A scheduled run is never waived; fix it before the release run.")
ranges = [u[4] for u in uncaught if len(u) > 4]
if ranges:
    print("Recheck the timed-out mutants with a longer limit, then pass --recheck reports/mutation/recheck.json:")
    print(f"  npx stryker run stryker.recheck.config.json --mutate \"{','.join(ranges)}\"")
unrecorded = [u[3] for u in uncaught if u[3]]
if unrecorded:
    print("To record a mutant you have checked (no input can make it behave differently, it never finishes, "
          "or it cannot run), copy its line into the record and write the reason:")
    for u in unrecorded:
        print(f"  {u}")
print(f"Verdict: {verdict}")
sys.exit(0 if mode == "scheduled" else code)
PY
