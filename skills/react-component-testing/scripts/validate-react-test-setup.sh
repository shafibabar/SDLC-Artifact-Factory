#!/bin/bash
# validate-react-test-setup.sh [<project-root>]
#
# Checks a React + TypeScript app's component-test, coverage and mutation setup
# against react-component-testing (decision D048 and the React decisions of
# 2026-11-29), before any run. Reads, under <project-root>: package.json, .nvmrc,
# vitest.config.*, stryker.config.json (or .mjs/.js), coverage-exclusions.txt,
# mutation/exclusions.txt, .github/workflows/*.y*ml and every file under src/.
# FAIL (exit 1):
#   - typescript or a test tool not pinned to an exact version (vitest, @vitest/coverage-v8 at
#     the same version, msw, jest-axe, @testing-library/react, /dom, /user-event,
#     /jest-dom, jsdom, @stryker-mutator/core and /vitest-runner at the same
#     version; axe-core when listed); one of them missing
#   - .nvmrc or engines.node missing or not Node 22
#   - Vitest: environment not jsdom; coverage provider not v8; coverage.include not
#     all of src; thresholds not 100 for lines and branches with perFile;
#     autoUpdate on; json or json-summary reporter missing; test-support folders
#     (src/test, __mocks__, __fixtures__) not excluded from coverage
#   - axe called without the WCAG 2.0/2.1/2.2 A and AA tags, or without
#     color-contrast, link-in-text-block and target-size switched off in the same
#     call (runOnly tags switch them back on, and jsdom gives wrong answers)
#   - MSW: onUnhandledRequest anywhere (MSW 3 ignores it); a listen() whose
#     onUnhandledFrame is missing, "warn" or "bypass", or a callback that does not
#     throw (defaults.error() only prints)
#   - a `Stryker disable` or coverage-ignore comment (v8, c8, istanbul) in product
#     code with no approved `lines` entry in mutation/exclusions.txt or
#     coverage-exclusions.txt
#   - StrykerJS: testRunner not vitest; no json reporter; thresholds.break set (the
#     score is not the verdict, and break fails a run whose survivors are all
#     recorded); incremental on; mutate not covering src; tsconfigFile naming a
#     missing file (the old TypeScript 7 workaround)
#   - typescript not pinned exactly, or pinned at 7 or later while StrykerJS is
#     10.1.1 (it crashed under TypeScript 7.0.2; pin 6.0.3)
#   - a workflow running mutation that is triggered by release (after publication),
#     has no schedule, a schedule less often than monthly, or no workflow_call;
#     a package script or workflow that updates snapshots (-u, --update) in CI
# WARN (exit 0): fireEvent in a test (user-event first); getByTestId and its
#   variants; vi.mock of the app's own module (mock only outside edges);
#   vi.useFakeTimers() without shouldAdvanceTime in a test that awaits user-event
#   or findBy (it hangs under Vitest); a container snapshot; onUnhandledFrame
#   "error" (errors the request only); setup without cleanup or
#   IS_REACT_ACT_ENVIRONMENT; *.spec files not excluded from Vitest; ignoreStatic,
#   excludedMutations or ignorers (each needs a `setting` exclusion); pending
#   exclusions.
# Exit 0 = no FAIL, 1 = at least one FAIL, 2 = usage.
set -uo pipefail
exec python3 -I - "$@" <<'PY'
import hashlib, json, os, re, sys

if len(sys.argv) > 2 or (len(sys.argv) == 2 and sys.argv[1].startswith("-")):
    print("usage: validate-react-test-setup.sh [<project-root>]")
    sys.exit(2)
root = os.path.realpath(sys.argv[1] if len(sys.argv) == 2 else ".")
fails, warns = [], []
def fail(where, msg): fails.append(f"FAIL {where}: {msg}")
def warn(where, msg): warns.append(f"WARN {where}: {msg}")
def text(path):
    try:
        return open(path, encoding="utf-8", errors="replace").read()
    except OSError:
        return None
def rel(path):
    return os.path.relpath(path, root).replace(os.sep, "/")

# --- versions --------------------------------------------------------------------------
pkg_text = text(os.path.join(root, "package.json"))
try:
    pkg = json.loads(pkg_text) if pkg_text else None
except ValueError:
    pkg = None
if pkg is None:
    fail("package.json", "missing or not JSON")
    pkg = {}
deps = {**pkg.get("dependencies", {}), **pkg.get("devDependencies", {})}
EXACT = re.compile(r"\d+\.\d+\.\d+(-[0-9A-Za-z.-]+)?")
REQUIRED = ["typescript", "vitest", "@vitest/coverage-v8", "msw", "jest-axe", "@testing-library/react", "@testing-library/dom",
            "@testing-library/user-event", "@testing-library/jest-dom", "jsdom", "@stryker-mutator/core",
            "@stryker-mutator/vitest-runner"]
for name in REQUIRED + [n for n in ("axe-core",) if n in deps]:
    v = deps.get(name)
    if v is None:
        fail("package.json", f"{name} is not a dependency")
    elif not EXACT.fullmatch(v):
        fail("package.json", f"{name} is \"{v}\": pin an exact version (no ^, ~, range or tag)")
for a, b in (("vitest", "@vitest/coverage-v8"), ("@stryker-mutator/core", "@stryker-mutator/vitest-runner")):
    if deps.get(a) and deps.get(b) and deps[a] != deps[b]:
        fail("package.json", f"{b} {deps[b]} differs from {a} {deps[a]}: they are released together")
nvm = (text(os.path.join(root, ".nvmrc")) or "").strip().lstrip("v")
if not re.match(r"22(\.|$)", nvm):
    fail(".nvmrc", f"must name Node 22 (the decided line), found \"{nvm or 'nothing'}\"")
eng = str(pkg.get("engines", {}).get("node", ""))
if not re.fullmatch(r"[\^~]?22(\.(\d+|x)){0,2}|>=\s*22(\.\d+){0,2}\s+<\s*23(\.0){0,2}", eng.strip()):
    fail("package.json", f"engines.node must hold the app to Node 22 (for example \">=22.12.0 <23\"), found \"{eng or 'nothing'}\"")
for name, script in pkg.get("scripts", {}).items():
    if re.search(r"\bvitest\b[^&|;]*\s(-u|--update)\b", script):
        fail("package.json", f"script {name} updates snapshots; never in CI (CI fails on missing and obsolete snapshots)")

# --- Vitest config ---------------------------------------------------------------------
vc_path = next((os.path.join(root, n) for n in ("vitest.config.ts", "vitest.config.mts", "vitest.config.js", "vitest.config.mjs")
                if os.path.isfile(os.path.join(root, n))), None)
vc = text(vc_path) if vc_path else None
if vc is None:
    fail("vitest.config.ts", "missing")
    vc = ""
else:
    where = rel(vc_path)
    if not re.search(r"environment:\s*[\"']jsdom[\"']", vc):
        fail(where, "environment must be jsdom")
    if not re.search(r"provider:\s*[\"']v8[\"']", vc):
        fail(where, "coverage.provider must be v8")
    inc = re.search(r"coverage:\s*\{.*?include:\s*\[([^\]]*)\]", vc, re.S)
    if not inc or not re.search(r"[\"']src(/\*\*[^\"']*)?[\"']", inc.group(1)):
        fail(where, "coverage.include must cover all of src (without it, files no test imports vanish)")
    th = re.search(r"thresholds:\s*\{([^}]*)\}", vc)
    t = th.group(1) if th else ""
    if not (re.search(r"\b100:\s*true", t) or (re.search(r"lines:\s*100\b", t) and re.search(r"branches:\s*100\b", t))) \
            or not re.search(r"perFile:\s*true", t):
        fail(where, "coverage.thresholds must be 100 for lines and branches with perFile: true")
    if re.search(r"autoUpdate:\s*true", vc):
        fail(where, "coverage.thresholds.autoUpdate must stay off")
    rep = re.search(r"reporter:\s*\[([^\]]*)\]", vc)
    if not rep or not re.search(r"[\"']json[\"']", rep.group(1)) or "json-summary" not in rep.group(1):
        fail(where, "coverage.reporter must include \"json\" and \"json-summary\" (the gate reads both)")
    exc = re.search(r"coverage:\s*\{.*?exclude:\s*\[([^\]]*)\]", vc, re.S)
    for folder in ("src/test", "__mocks__", "__fixtures__"):
        if not exc or folder not in exc.group(1):
            fail(where, f"coverage.exclude must list the test-support folder {folder}")
    if not re.search(r"setupFiles", vc):
        fail(where, "no setupFiles: jest-dom, axe matchers, cleanup and MSW are registered there")
    if not re.search(r"\*\*/\*\.spec\.|e2e", vc):
        warn(where, "Vitest's default include also picks up *.spec.ts: exclude the Playwright specs")

# --- source files ------------------------------------------------------------------------
src = os.path.join(root, "src")
files = []
for d, dirs, names in os.walk(src):
    dirs[:] = sorted(x for x in dirs if x != "node_modules" and not x.startswith("."))
    files += [os.path.join(d, n) for n in sorted(names) if n.endswith((".ts", ".tsx", ".js", ".jsx", ".mts", ".mjs"))]
if not files:
    fail("src", "no source files")
def is_test(r): return bool(re.search(r"\.(test|spec)\.[cm]?[jt]sx?$", r)) or "/__tests__/" in f"/{r}"
def is_support(r): return r.startswith("src/test/") or bool({"__mocks__", "__fixtures__"} & set(r.split("/")[:-1]))

def approvals(path):
    out, pending = set(), []
    for l in (text(os.path.join(root, path)) or "").splitlines():
        p = [x.strip() for x in l.split("|")]
        if len(p) == 4 and p[1].startswith("lines "):
            if re.fullmatch(r"approved \d{4}-\d{2}-\d{2}", p[2]):
                out.add((p[0], p[1][6:]))
            else:
                pending.append(p[0])
    for p in pending:
        warn(path, f"{p}: pending entries exclude nothing until the product owner approves them")
    return out
mut_ok, cov_ok = approvals("mutation/exclusions.txt"), approvals("coverage-exclusions.txt")
TAGS = ("wcag2a", "wcag2aa", "wcag21a", "wcag21aa", "wcag22aa")
BROWSER = ("color-contrast", "link-in-text-block", "target-size")
setup_seen = False
for f in files:
    r, body = rel(f), text(f) or ""
    code = re.sub(r"//[^\n]*|/\*.*?\*/", "", body, flags=re.S)
    if "onUnhandledRequest" in code:
        fail(r, "onUnhandledRequest is ignored by MSW 3 (unhandled requests then only warn): use onUnhandledFrame")
    for m in re.finditer(r"\.listen\(", code):
        depth, i = 1, m.end()
        while i < len(code) and depth:
            depth += {"(": 1, ")": -1}.get(code[i], 0)
            i += 1
        opt = code[m.end():i - 1]
        if "onUnhandledFrame" not in opt:
            fail(r, "server.listen without onUnhandledFrame: MSW 3 then only warns about an unhandled request")
        elif re.search(r"onUnhandledFrame:\s*[\"'](warn|bypass)[\"']", opt):
            fail(r, "onUnhandledFrame must fail the test, not warn or bypass")
        elif re.search(r"onUnhandledFrame:\s*[\"']error[\"']", opt):
            warn(r, "onUnhandledFrame: \"error\" errors the request only; record it and fail the test in afterEach")
        elif "throw" not in opt:
            fail(r, "the onUnhandledFrame callback must throw (defaults.error() only prints)")
    if re.search(r"\baxe\s*\(", code) and re.search(r"from\s+[\"'](jest-axe|vitest-axe)", code):
        if not all(t in code for t in TAGS) or not all(b in code for b in BROWSER) or "enabled: false" not in code:
            fail(r, "axe must run with runOnly " + ", ".join(TAGS) + " and switch off " + ", ".join(BROWSER)
                 + " in the same call (runOnly re-enables them; jsdom cannot measure them)")
    if "setupFiles" in vc and re.search(r"setupServer|toHaveNoViolations|jest-dom", code) and is_support(r) and "afterEach" in code:
        setup_seen = True
        if "cleanup" not in code or "IS_REACT_ACT_ENVIRONMENT" not in code:
            warn(r, "with Vitest globals off, the setup file must call cleanup in afterEach and set IS_REACT_ACT_ENVIRONMENT")
    if is_test(r):
        if re.search(r"\bfireEvent\b\s*[.(]", code):
            warn(r, "fireEvent: use user-event for every interaction it has a method for")
        if re.search(r"\b(get|query|find)(All)?ByTestId\b", code):
            warn(r, "ByTestId query: query by role or label first; a test id proves nothing a user can find")
        for spec in re.findall(r"vi\.mock\(\s*[\"'](\.{1,2}/[^\"']+)", code):
            warn(r, f"vi.mock(\"{spec}\") mocks the app's own module: fake only the network, clock, telemetry or missing browser features")
        if re.search(r"(container|asFragment\(\))\s*\)\s*\.toMatch(Inline)?Snapshot", code):
            warn(r, "a rendered-container snapshot: assert behaviour instead")
        if re.search(r"useFakeTimers\(\s*\)", code) and re.search(r"\buser\.|userEvent|findBy", code):
            warn(r, "vi.useFakeTimers() without shouldAdvanceTime: user-event and findBy wait for ever under Vitest")
        continue
    if is_support(r):
        continue
    for n, line in enumerate(body.splitlines(), 1):
        fp = hashlib.sha256(line.strip().encode()).hexdigest()[:12]
        if re.search(r"Stryker\s+disable", line) and (r, fp) not in mut_ok:
            fail(r, f"line {n}: a `Stryker disable` comment with no approved entry in mutation/exclusions.txt "
                    f"(to propose: {r} | lines {fp} | pending | <reason>); record survivors in mutation/mutant-record.txt instead")
    marks = [l.strip() for l in body.splitlines() if re.search(r"(/[*/]|^\s*\*).*\b(v8|c8|istanbul)\s+ignore\b", l)]
    if marks:
        fp = hashlib.sha256("\n".join(marks).encode()).hexdigest()[:12]
        if (r, fp) not in cov_ok:
            fail(r, f"coverage-ignore comments with no approved entry in coverage-exclusions.txt (to propose: {r} | lines {fp} | pending | <reason>)")
if files and not setup_seen:
    warn("src/test", "no setup file found that registers MSW, jest-dom and cleanup")

# --- StrykerJS ----------------------------------------------------------------------------
sk_path = next((os.path.join(root, n) for n in ("stryker.config.json", "stryker.conf.json", "stryker.config.mjs", "stryker.config.js")
                if os.path.isfile(os.path.join(root, n))), None)
if not sk_path:
    fail("stryker.config.json", "missing")
else:
    where, raw = rel(sk_path), text(sk_path) or ""
    try:
        sk = json.loads(raw) if sk_path.endswith(".json") else None
    except ValueError:
        sk = None
        fail(where, "not JSON")
    def has(key, pattern):
        if sk is not None:
            return bool(re.search(pattern, json.dumps(sk.get(key))))
        return bool(re.search(key + r"\W+" + pattern, raw))
    if not has("testRunner", r"vitest"):
        fail(where, "testRunner must be vitest")
    if not has("reporters", r"\bjson\b"):
        fail(where, "reporters must include json (the verdict reads reports/mutation/mutation.json)")
    br = (sk or {}).get("thresholds", {}).get("break") if sk is not None else (re.search(r"break\W+(\d+)", raw) or [None, None])[1]
    if br not in (None, "null"):
        fail(where, "thresholds.break must be null: StrykerJS's score is not the verdict, and break fails a run whose survivors are all recorded")
    if has("incremental", r"true"):
        fail(where, "incremental must be off: the release run covers everything from scratch")
    if not has("mutate", r"src/") or not has("mutate", r"!src/test"):
        fail(where, "mutate must cover src and negate test files and src/test")
    for key in ("ignoreStatic", "ignorers"):
        if has(key, r"true|\[\s*\"") and key in raw:
            warn(where, f"{key} hides mutants: list it as a `setting` exclusion for the product owner")
    if re.search(r"excludedMutations\W+\[\s*\"", raw):
        warn(where, "mutator.excludedMutations hides mutants: list it as a `setting` exclusion for the product owner")
    tsfile = (sk or {}).get("tsconfigFile") if sk is not None else (re.search(r"tsconfigFile\W+[\"']([^\"']+)", raw) or [None, None])[1]
    if tsfile and not os.path.isfile(os.path.join(root, tsfile)):
        fail(where, f"tsconfigFile \"{tsfile}\" names no file: that was the TypeScript 7 workaround; TypeScript is "
                    "pinned at 6.0.3 instead (product owner, 2026-11-30), so remove the line")
ts = re.match(r"(\d+)\.", deps.get("typescript", ""))
if ts and int(ts.group(1)) >= 7 and deps.get("@stryker-mutator/core") == "10.1.1":
    fail("package.json", f"typescript {deps['typescript']}: StrykerJS 10.1.1 crashed under TypeScript 7.0.2 "
         "(\"parseConfigFileTextToJson is not a function\"); pin typescript 6.0.3 until StrykerJS supports 7")

# --- workflows ----------------------------------------------------------------------------
wdir = os.path.join(root, ".github", "workflows")
workflows = sorted(os.path.join(wdir, n) for n in (os.listdir(wdir) if os.path.isdir(wdir) else []) if n.endswith((".yml", ".yaml")))
mut_wf = []
for path in workflows:
    w = text(path) or ""
    if re.search(r"\bvitest\b[^\n]*\s(-u|--update)\b", w):
        fail(rel(path), "updates snapshots in CI")
    if not re.search(r"stryker run|make mutation|npm run mutation", w):
        continue
    mut_wf.append(os.path.basename(path))
    on = re.search(r"^on:\s*\n((?:[ \t]+[^\n]*\n?|\s*\n)*)", w, re.M)
    if (on and re.search(r"^\s+release:", on.group(1), re.M)) or re.search(r"^on:\s*\[?[^\n]*\brelease\b", w, re.M):
        fail(rel(path), "triggered by release: that event fires after publication; the publishing job must `needs` the mutation job")
    if True:
        if "workflow_call" not in w:
            fail(rel(path), "no workflow_call: the release workflow cannot make publication wait for it")
        crons = re.findall(r"cron:\s*[\"']([^\"']+)[\"']", w)
        if not crons:
            fail(rel(path), "no schedule: scheduled runs between releases are required (monthly by default)")
        for c in crons:
            f5 = c.split()
            if len(f5) == 5 and f5[3] != "*":
                fail(rel(path), f"schedule \"{c}\" runs less often than monthly; more often is allowed, never less")
if workflows and not mut_wf:
    fail(".github/workflows", "no workflow runs the mutation testing (npm run mutation)")
callers = []
for path in workflows:
    w = text(path) or ""
    for m in re.finditer(r"^  ([A-Za-z0-9_-]+):\s*\n((?:    [^\n]*\n?)+)", w, re.M):
        if re.search(r"uses:\s*\./\.github/workflows/\S+", m.group(2)) and any(n in m.group(2) for n in mut_wf):
            callers.append(bool(re.search(r"needs:\s*\[?[^\n\]]*\b" + re.escape(m.group(1)) + r"\b", w)))
if mut_wf and not any(callers):
    fail(".github/workflows", "no publishing workflow calls the mutation workflow as a job its publish job needs; "
         "the release must wait for the full run")

for line in fails + warns:
    print(line)
print(f"{len(fails)} FAIL, {len(warns)} WARN")
sys.exit(1 if fails else 0)
PY
