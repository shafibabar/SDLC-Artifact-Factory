#!/bin/bash
# check-react-e2e-run.sh --report <playwright json> --target <browser-target.json>
#   --selection <journeys|quarantine|smoke|visual> [--axe-dir <dir>] [--run-id <id>]
#   [--quarantine <file>] [--exclusions <file>] [--release]
#   [--must <file> --features <dir>] [--today YYYY-MM-DD]
#
# The verdict on one selection of the browser suite, from Playwright's JSON
# reporter output and the axe results the suite's scan helper wrote. Playwright's
# own exit status is not the verdict: it passes a run with an approved-looking
# skip, a run against the wrong address, a scan that never ran target-size, or a
# Must Have criterion no test proves.
#
# FAIL rules: ERROR (an error outside a test, e.g. a refused target or a
# test.only under forbidOnly), FAILED, FLAKY (passed only on its retry, outside
# the quarantine selection), SKIP (any skipped or fixme test), NOTRACE (a failed
# or flaky test with no trace-id annotation), TARGET (the suite's base URL or
# run id is not the run marker's), BROWSER (Chromium missing; on the release run
# Firefox or WebKit missing), AXE (a violation not in the approved exclusions),
# NOAXE (journeys or smoke with no scan), TARGETSIZE (a scan in which target-size
# or color-contrast did not run), EXCLUSION (an exclusion line without reason
# or approval), QUARANTINE (a malformed line), EXPIRED (a deadline passed),
# STALE (an entry matching no test in the quarantine selection), UNCOVERED (a
# Must Have criterion with no passing test whose title or tag carries its id).
# NEEDS-REVIEW lines (axe "incomplete", contrast above all) do not block; they
# go in the report for the product owner.
#
# Exit 0 = PASS; 1 = FAIL; 2 = usage; 4 = INVALID (no report, an unreadable
# report, or no test ran: nothing is concluded).
set -uo pipefail
exec python3 -I - "$@" << 'PY'
import datetime, glob, json, os, re, sys

USAGE = ("usage: check-react-e2e-run.sh --report <json> --target <json> --selection <journeys|quarantine|smoke|visual> "
         "[--axe-dir <dir>] [--run-id <id>] [--quarantine <file>] [--exclusions <file>] [--release] "
         "[--must <file> --features <dir>] [--today YYYY-MM-DD]")
opts = {"release": False}
args = sys.argv[1:]
valued = {"--report", "--target", "--selection", "--axe-dir", "--run-id", "--quarantine", "--exclusions", "--must", "--features", "--today"}
while args:
    flag = args.pop(0)
    if flag == "--release":
        opts["release"] = True
    elif flag in valued and args:
        opts[flag[2:]] = args.pop(0)
    else:
        print(USAGE)
        sys.exit(2)
if not opts.get("report") or not opts.get("target") or opts.get("selection") not in {"journeys", "quarantine", "smoke", "visual"}:
    print(USAGE)
    sys.exit(2)
if bool(opts.get("must")) != bool(opts.get("features")):
    print("usage: --must and --features go together")
    sys.exit(2)
selection = opts["selection"]
today = opts.get("today") or datetime.date.today().isoformat()
if not re.fullmatch(r"\d{4}-\d{2}-\d{2}", today):
    print(USAGE)
    sys.exit(2)

fails = []


def fail(rule, message):
    fails.append(f"FAIL {rule} {message}")


def invalid(message):
    if fails:  # the lists themselves are broken: that is a failure whatever ran
        print(f"NOTE {message}")
        print("\n".join(fails))
        print("VERDICT: FAIL")
        sys.exit(1)
    print(f"INVALID {message}")
    print("VERDICT: INVALID")
    sys.exit(4)


# ------------------------------------------------------------------ quarantine list
quarantine = []
if opts.get("quarantine") and os.path.isfile(opts["quarantine"]):
    for number, raw in enumerate(open(opts["quarantine"], encoding="utf-8"), 1):
        line = raw.strip()
        if not line or line.startswith("#"):
            continue
        parts = [p.strip() for p in line.split("|")]
        if len(parts) != 3 or not parts[0] or not re.fullmatch(r"https?://\S+", parts[1]) or not re.fullmatch(r"\d{4}-\d{2}-\d{2}", parts[2]):
            fail("QUARANTINE", f"{opts['quarantine']}:{number}: needs '<test title> | <issue URL> | <deadline YYYY-MM-DD>'")
            continue
        if parts[2] < today:
            fail("EXPIRED", f"{opts['quarantine']}:{number}: quarantine of {parts[0]!r} ended on {parts[2]}: fix it or delete it with a record")
        quarantine.append(parts[0])
quarantined = set(quarantine)

# ------------------------------------------------------------------ approved axe exclusions
exclusions = set()
if opts.get("exclusions") and os.path.isfile(opts["exclusions"]):
    for number, raw in enumerate(open(opts["exclusions"], encoding="utf-8"), 1):
        line = raw.strip()
        if not line or line.startswith("#"):
            continue
        parts = [p.strip() for p in line.split("|")]
        if len(parts) != 4 or not all(parts) or not re.search(r"\d{4}-\d{2}-\d{2}", parts[3]):
            fail("EXCLUSION", f"{opts['exclusions']}:{number}: needs '<rule> | <target> | <reason> | <approved by, YYYY-MM-DD>'")
            continue
        exclusions.add((parts[0], parts[1]))

# ------------------------------------------------------------------ report
path = opts["report"]
if not os.path.isfile(path) or os.path.getsize(path) == 0:
    invalid(f"no Playwright report at {path}: the suite did not run or did not write its JSON reporter output")
try:
    report = json.load(open(path, encoding="utf-8"))
except (OSError, ValueError) as exc:
    invalid(f"the report {path} is not readable JSON: {exc}")
if not isinstance(report, dict) or "suites" not in report:
    invalid(f"the report {path} is not Playwright JSON reporter output")

for error in report.get("errors") or []:
    message = " ".join(str(error.get("message", error)).split())[:300]
    rule = "ERROR"
    if "forbidOnly" in message or ".only" in message:
        message = "a test.only or describe.only is in the suite (forbidOnly): " + message
    fail(rule, message)

tests = []  # (project, title, tags, status, results, annotations)


def walk(suite, titles):
    here = titles + ([suite["title"]] if suite.get("title") and not suite.get("file") == suite.get("title") else [])
    for spec in suite.get("specs") or []:
        for test in spec.get("tests") or []:
            annotations = list(test.get("annotations") or [])
            for result in test.get("results") or []:
                annotations += result.get("annotations") or []
            tests.append({
                "project": test.get("projectName", ""),
                "title": spec.get("title", ""),
                "file": spec.get("file", ""),
                "tags": [t.lstrip("@") for t in spec.get("tags") or []] + [t.lstrip("@") for t in test.get("tags") or []],
                "status": test.get("status", ""),
                "results": test.get("results") or [],
                "annotations": annotations,
            })
    for child in suite.get("suites") or []:
        walk(child, here)


for suite in report.get("suites") or []:
    walk(suite, [])

own = [t for t in tests if t["project"] != "setup"]
ran = [t for t in own if t["status"] in {"expected", "unexpected", "flaky"}]
if not ran:
    invalid("no test of the selection ran: a selection that proves nothing is not a pass")

# ------------------------------------------------------------------ target
try:
    target = json.load(open(opts["target"], encoding="utf-8"))
except (OSError, ValueError) as exc:
    target = None
    fail("TARGET", f"no readable target file {opts['target']}: the suite's guard did not record where it ran ({exc})")
metadata = (report.get("config") or {}).get("metadata") or {}
if target is not None:
    if target.get("mode") == "run":
        if not opts.get("run-id"):
            fail("TARGET", "the target is a run's cluster but no --run-id was given to compare it with")
        elif target.get("runId") != opts["run-id"]:
            fail("TARGET", f"the target belongs to run {target.get('runId')!r}, this run is {opts['run-id']!r}")
        if not re.fullmatch(r"http://127\.0\.0\.1:\d{1,5}", str(target.get("web", ""))):
            fail("TARGET", f"the target {target.get('web')!r} is not a loopback address from the run marker")
    elif target.get("mode") == "smoke":
        if selection != "smoke":
            fail("TARGET", f"a deployed address is the target of the {selection} selection; only smoke may address one")
    else:
        fail("TARGET", f"unknown target mode {target.get('mode')!r}")
    if metadata.get("baseURL") != target.get("web"):
        fail("TARGET", f"the suite ran against {metadata.get('baseURL')!r}, the guarded target is {target.get('web')!r}")
    if target.get("mode") == "run" and metadata.get("runId") != target.get("runId"):
        fail("TARGET", f"the suite's run id {metadata.get('runId')!r} is not the target's {target.get('runId')!r}")

# ------------------------------------------------------------------ tests
for t in own:
    name = f"[{t['project']}] {t['title']}"
    attempts = ", ".join(f"retry {r.get('retry')}: {r.get('status')}" for r in t["results"]) or "no attempt"
    trace = [a.get("description") for a in t["annotations"] if a.get("type") == "trace-id"]
    if t["status"] == "skipped":
        fail("SKIP", f"{name}: skipped or fixme; a skip proves nothing and carries no issue or deadline (use e2e/quarantine.txt)")
        continue
    if t["status"] == "unexpected":
        if selection == "quarantine":
            print(f"QUARANTINED-FAILED {name} ({attempts}); proves nothing, does not block")
        else:
            fail("FAILED", f"{name} ({attempts}) trace_id={trace[-1] if trace else 'none'}")
    elif t["status"] == "flaky":
        if selection == "quarantine":
            print(f"QUARANTINED-FLAKY {name} ({attempts}); proves nothing, does not block")
        else:
            fail("FLAKY", f"{name} passed only on its retry ({attempts}) trace_id={trace[0] if trace else 'none'}: a retried pass is flaky, not green")
    elif selection == "quarantine":
        print(f"QUARANTINED-PASSED {name}; still proves nothing until it is restored")
    if t["status"] in {"unexpected", "flaky"} and not trace:
        fail("NOTRACE", f"{name} failed with no trace-id annotation (it failed before the trace fixture ran, or the fixture is missing)")
    if selection != "quarantine" and t["title"] in quarantined:
        fail("QUARANTINE", f"{name} is in the quarantine list but ran in the blocking selection")

if selection == "quarantine":
    titles = {t["title"] for t in own}
    for entry in quarantine:
        if entry not in titles:
            fail("STALE", f"quarantine entry {entry!r} matches no test: restore it, or delete it with a record")

# ------------------------------------------------------------------ browsers
projects = {re.sub(r"^(smoke|visual)-", "", t["project"]) for t in ran}
if selection in {"journeys", "smoke"}:
    if "chromium" not in projects:
        fail("BROWSER", "Chromium did not run; it runs on every run")
    if opts["release"]:
        for browser in ("firefox", "webkit"):
            if browser not in projects:
                fail("BROWSER", f"{browser} did not run; the release run covers Chromium, Firefox and WebKit")

# ------------------------------------------------------------------ axe
scans = sorted(glob.glob(os.path.join(opts.get("axe-dir") or "", "*.json"))) if opts.get("axe-dir") else []
if selection in {"journeys", "smoke"} and not scans:
    fail("NOAXE", "no accessibility scan results: every journey checkpoint runs the axe helper")
scanned_projects = set()
for scan_path in scans:
    try:
        scan = json.load(open(scan_path, encoding="utf-8"))
    except (OSError, ValueError) as exc:
        fail("AXE", f"{scan_path}: unreadable scan result ({exc})")
        continue
    where = f"[{scan.get('project')}] {scan.get('test')} @ {scan.get('checkpoint')}"
    scanned_projects.add(re.sub(r"^(smoke|visual)-", "", str(scan.get("project"))))
    tags = set(scan.get("tags") or [])
    missing = {"wcag2a", "wcag2aa", "wcag21a", "wcag21aa", "wcag22aa"} - tags
    if missing:
        fail("AXE", f"{where}: scanned without the tags {sorted(missing)}; WCAG 2.2 AA needs all five")
    if not scan.get("targetSizeRan") or not scan.get("colorContrastRan"):
        fail("TARGETSIZE", f"{where}: target-size or color-contrast did not run, so the scan is not WCAG 2.2 AA")
    for violation in scan.get("violations") or []:
        for node in violation.get("nodes") or []:
            key = (violation.get("id"), json.dumps(node.get("target"), separators=(",", ":")))
            loose = (violation.get("id"), json.dumps(node.get("target")))
            if key in exclusions or loose in exclusions:
                print(f"EXCLUDED {where}: {violation.get('id')} {node.get('target')} (approved exclusion)")
            else:
                fail("AXE", f"{where}: {violation.get('id')} {node.get('target')}")
    for item in scan.get("incomplete") or []:
        for node in item.get("nodes") or []:
            print(f"NEEDS-REVIEW {where}: {item.get('id')} {node.get('target')} could not be decided automatically"
                  + (" (contrast not measured: check it by hand and record the result)" if item.get("id") == "color-contrast" else ""))
if opts["release"] and selection == "journeys":
    for browser in ("chromium", "firefox", "webkit"):
        if scans and browser not in scanned_projects:
            fail("NOAXE", f"no accessibility scan ran in {browser} on the release run")

# ------------------------------------------------------------------ criteria
if opts.get("must") and selection == "journeys":
    must = set()
    for raw in open(opts["must"], encoding="utf-8"):
        line = raw.split("#", 1)[0].strip()
        if line:
            must.add(line)
    criteria = set()
    feature_files = sorted(glob.glob(os.path.join(opts["features"], "**", "*.feature"), recursive=True))
    if not feature_files:
        fail("UNCOVERED", f"no feature files under {opts['features']}: Must Have criteria cannot be checked")
    for feature in feature_files:
        for found in re.findall(r"@(AC-(US-\d+)\.\d+)", open(feature, encoding="utf-8").read()):
            criterion, story = found
            if criterion in must or story in must:
                criteria.add(criterion)
    passing = [t for t in own if t["status"] == "expected"]
    for criterion in sorted(criteria, key=lambda c: [int(x) for x in re.findall(r"\d+", c)]):
        pattern = re.compile(rf"(^|[^\w.]){re.escape(criterion)}($|[^\w.])")
        if not any(pattern.search(t["title"]) or criterion in t["tags"] for t in passing):
            fail("UNCOVERED", f"Must Have criterion {criterion} has no passing browser test carrying its id"
                 + (" (quarantined: unproven until restored)" if any(criterion in q for q in quarantine) else ""))

count = {k: sum(1 for t in own if t["status"] == k) for k in ("expected", "unexpected", "flaky", "skipped")}
print(f"NOTE selection={selection} tests={len(own)} passed={count['expected']} failed={count['unexpected']} "
      f"flaky={count['flaky']} skipped={count['skipped']} scans={len(scans)} browsers={','.join(sorted(projects)) or 'none'}")
if fails:
    print("\n".join(fails))
    print("VERDICT: FAIL")
    sys.exit(1)
print("VERDICT: PASS")
sys.exit(0)
PY
