#!/bin/bash
# validate-react-e2e-setup.sh <web app root>
#
# Text checks on a product's Playwright browser suite and what runs it:
# package.json, playwright.config.*, the files under e2e/, .gitignore, the
# Vitest configuration, and .github/workflows. It needs no Node, browser or
# cluster and runs nothing: it finds the known mistakes, it does not prove a
# suite is good.
#
# FAIL rules: PIN (@playwright/test or @axe-core/playwright not pinned exactly),
# IMAGE (a Playwright image tag that is not the pinned version, or not
# -noble/-jammy), CONFIG (retries not 1, trace not on-first-retry, forbidOnly
# or failOnFlakyTests missing), GUARD (the base URL not taken from the run
# marker guard; an address read from the environment), SKIP (test.skip,
# test.fixme or describe.skip in a spec), ONLY (test.only or describe.only),
# AUTH (e2e/.auth not git-ignored), POLL (expect.poll on the page or a
# locator), SLEEP (waitForTimeout, setTimeout as a wait), VITEST (Vitest would
# collect the e2e specs), AXE (a scan without the five WCAG 2.2 AA tags, with
# color-contrast or target-size switched off, or .options() after the tags),
# SCREENSHOT (toHaveScreenshot outside e2e/visual/, a visual spec with no
# committed -snapshots/ folder, --update-snapshots in a workflow), PRTRIGGER
# (a workflow running the browser suite on pull_request), RELEASE (a
# release: trigger as the gate, or a publishing job that does not need the
# browser suite), PERMISSIONS, QUARANTINE (a malformed quarantine line),
# LABEL (getByLabel or ariaSnapshot in a spec that runs the accessibility scan:
# Playwright 1.65.1's Firefox crashes the page on them after a scan, every time,
# so the release run would fail; find controls with getByRole(role, { name })).
# WARN rules: NODE (.nvmrc not 22), WORKERS (no workers setting), SELECTOR
# (CSS, XPath or test id where a role or label would do).
# Exit 0 = no FAIL (each WARN needs judgement); 1 = at least one FAIL;
# 2 = usage, a missing path, or nothing to check.
set -uo pipefail
if [ "$#" -ne 1 ] || [ ! -d "$1" ]; then
  echo "usage: validate-react-e2e-setup.sh <web app root>" >&2
  exit 2
fi
exec python3 -I - "$1" << 'PY'
import glob, json, os, re, sys

root = sys.argv[1]
fails = warns = 0


def report(level, rule, path, line, message):
    global fails, warns
    fails += level == "FAIL"
    warns += level == "WARN"
    rel = os.path.relpath(path, root) if path else "-"
    print(f"{level} {rule} {rel}:{line}: {message}")


def read(path):
    try:
        return open(path, encoding="utf-8", errors="replace").read()
    except OSError:
        return None


def line_of(text, index):
    return text[:index].count("\n") + 1


def strip_comments(text):
    # Blank out // and /* */ comments, keeping line numbers and strings.
    out, i, n = [], 0, len(text)
    while i < n:
        c = text[i]
        if c in "\"'`":
            j = i + 1
            while j < n and text[j] != c:
                j += 2 if text[j] == "\\" else 1
            out.append(text[i:j + 1]); i = j + 1
        elif text.startswith("//", i):
            j = text.find("\n", i); j = n if j < 0 else j
            out.append(" " * (j - i)); i = j
        elif text.startswith("/*", i):
            j = text.find("*/", i + 2); j = n if j < 0 else j + 2
            out.append(re.sub(r"[^\n]", " ", text[i:j])); i = j
        else:
            out.append(c); i += 1
    return "".join(out)


# ------------------------------------------------------------------ package.json
pkg_path = os.path.join(root, "package.json")
pkg_text = read(pkg_path)
if pkg_text is None:
    print(f"ERROR: no package.json in {root}")
    sys.exit(2)
try:
    pkg = json.loads(pkg_text)
except ValueError as exc:
    print(f"ERROR: package.json is not JSON: {exc}")
    sys.exit(2)
deps = {**(pkg.get("dependencies") or {}), **(pkg.get("devDependencies") or {})}
pinned = {}
for name in ("@playwright/test", "@axe-core/playwright"):
    version = deps.get(name)
    if version is None:
        report("FAIL", "PIN", pkg_path, 1, f"{name} is not a dependency")
    elif not re.fullmatch(r"\d+\.\d+\.\d+", version):
        report("FAIL", "PIN", pkg_path, 1, f"{name} is {version!r}; pin the exact version (the container image and the browsers must match it)")
    else:
        pinned[name] = version
if "playwright" in deps and deps["playwright"] != deps.get("@playwright/test"):
    report("FAIL", "PIN", pkg_path, 1, "playwright and @playwright/test differ; keep one, pinned")
nvmrc = read(os.path.join(root, ".nvmrc"))
if nvmrc is None or not nvmrc.strip().lstrip("v").startswith("22"):
    report("WARN", "NODE", os.path.join(root, ".nvmrc"), 1, "Node 22 is pinned in .nvmrc and engines (@axe-core/playwright needs 22.12 or later)")

# ------------------------------------------------------------------ files
files = []
for base, dirs, names in os.walk(root):
    dirs[:] = sorted(d for d in dirs if d not in {".git", "node_modules", "dist", "e2e-evidence", "e2e-results", "test-results", "playwright-report"})
    files += [os.path.join(base, n) for n in sorted(names)]
rel = lambda p: os.path.relpath(p, root).replace(os.sep, "/")
code = [p for p in files if re.search(r"\.(c|m)?[jt]sx?$", p)]
e2e_code = [p for p in code if rel(p).startswith("e2e/")]
specs = [p for p in e2e_code if re.search(r"\.(spec|test|setup)\.[cm]?[jt]sx?$", p)]
configs = [p for p in code if re.fullmatch(r"playwright\.config\.[cm]?[jt]s", os.path.basename(p)) and "/" not in rel(p)]
workflows = [p for p in files if re.search(r"(^|/)\.github/workflows/[^/]+\.ya?ml$", rel(p))]
if not configs and not e2e_code:
    print(f"ERROR: no playwright.config.* and no e2e/ folder under {root}: nothing to check")
    sys.exit(2)

# ------------------------------------------------------------------ playwright.config
for path in configs:
    text = strip_comments(read(path) or "")
    for rule, pattern, message in (
        ("CONFIG", r"\bretries\s*:\s*1\b", "retries: 1 (the one retry test-pyramid allows at end-to-end); never more, never 0 with on-first-retry"),
        ("CONFIG", r"\btrace\s*:\s*[\"']on-first-retry[\"']", "trace: 'on-first-retry', so the retry of a failed test is recorded"),
        ("CONFIG", r"\bforbidOnly\s*:\s*(true|!!\s*process\.env\.CI)\b", "forbidOnly, so a test.only fails the run"),
        ("CONFIG", r"\bfailOnFlakyTests\s*:", "failOnFlakyTests, so a pass on the retry fails the blocking run"),
        ("GUARD", r"\bresolveRunTarget\s*\(", "the base URL comes from resolveRunTarget() (the run marker), never from an environment variable"),
    ):
        if not re.search(pattern, text):
            report("FAIL", rule, path, 1, f"missing: {message}")
    for m in re.finditer(r"\bretries\s*:\s*(\d+|process[^,\n]*)", text):
        if m.group(1) != "1":
            report("FAIL", "CONFIG", path, line_of(text, m.start()), f"retries: {m.group(1)}; the end-to-end layer allows exactly one retry")
    if not re.search(r"\bworkers\s*:", text):
        report("WARN", "WORKERS", path, 1, "no workers setting; Playwright's CI guidance is 1, wider runs shard")
    if re.search(r"\bwebServer\s*:", text):
        report("FAIL", "GUARD", path, line_of(text, text.index("webServer")), "webServer starts the app outside the run's cluster; the suite runs against the cluster's own deployment")
    if re.search(r"\b(grepInvert|testIgnore)\s*:\s*(?!quarantined)", text) and "readQuarantine" not in text:
        report("FAIL", "QUARANTINE", path, 1, "tests are left out without the quarantine list file (issue and deadline)")

for path in configs + e2e_code:
    text = strip_comments(read(path) or "")
    for m in re.finditer(r"process\.env\.(E2E_BASE_URL|BASE_URL|E2E_ADDR_[A-Z0-9_]+|PLAYWRIGHT_BASE_URL)", text):
        report("FAIL", "GUARD", path, line_of(text, m.start()), f"an address from {m.group(1)}: one wrong value aims the suite at a real environment; take addresses from the run marker")
    for m in re.finditer(r"baseURL\s*:\s*[\"'`]https?://", text):
        report("FAIL", "GUARD", path, line_of(text, m.start()), "a fixed base URL; it comes from the run marker")

# ------------------------------------------------------------------ specs
for path in specs:
    raw = read(path) or ""
    text = strip_comments(raw)
    for m in re.finditer(r"\b(test|it|describe|test\.describe)\.(skip|fixme)\s*\(", text):
        report("FAIL", "SKIP", path, line_of(text, m.start()), f"{m.group(0)[:-1]} runs nothing and carries no issue or deadline; quarantine through e2e/quarantine.txt")
    for m in re.finditer(r"\b(test|it|describe|test\.describe)\.only\s*\(", text):
        report("FAIL", "ONLY", path, line_of(text, m.start()), "a focused test: the rest of the suite would not run")
    for m in re.finditer(r"\bwaitForTimeout\s*\(", text):
        report("FAIL", "SLEEP", path, line_of(text, m.start()), "a fixed wait is flaky or slow; wait for a visible outcome with a web-first assertion")
    for m in re.finditer(r"new\s+Promise\s*\([^)]*setTimeout", text):
        report("FAIL", "SLEEP", path, line_of(text, m.start()), "a sleep built from setTimeout; wait for a condition")
    for m in re.finditer(r"expect\s*\.\s*poll\s*\(", text):
        body = text[m.end():m.end() + 400]
        if re.search(r"\bpage\.|locator|getBy|isVisible|textContent|innerText", body):
            report("FAIL", "POLL", path, line_of(text, m.start()), "expect.poll on the page; a web-first assertion (toBeVisible, toHaveText, toContainText) already retries")
    for m in re.finditer(r"toHaveScreenshot\s*\(", text):
        if not rel(path).startswith("e2e/visual/"):
            report("FAIL", "SCREENSHOT", path, line_of(text, m.start()), "screenshot comparison only on named pages under e2e/visual/, in the pinned container")
    if re.search(r"toHaveScreenshot\s*\(", text) and rel(path).startswith("e2e/visual/"):
        if not os.path.isdir(path + "-snapshots"):
            report("FAIL", "SCREENSHOT", path, 1, f"no committed {os.path.basename(path)}-snapshots/ folder with the approved images")
    if re.search(r"\bcheckpoint\s*\(|\bscan\s*\(|AxeBuilder", text):
        for m in re.finditer(r"\.(getByLabel|ariaSnapshot)\s*\(", text):
            report("FAIL", "LABEL", path, line_of(text, m.start()), f"{m.group(1)} in a file that runs the accessibility scan: Playwright 1.65.1's Firefox crashes the page on it after a scan (Playwright #44135); use getByRole(role, {{ name }})")
    for m in re.finditer(r"locator\(\s*[\"'`](//|xpath=|\.|#|\[)|getByTestId\s*\(", text):
        report("WARN", "SELECTOR", path, line_of(text, m.start()), "a CSS, XPath or test-id selector; find elements by role or label")

# ------------------------------------------------------------------ axe
axe_files = [p for p in e2e_code if "@axe-core/playwright" in (read(p) or "")]
if e2e_code and not axe_files:
    report("FAIL", "AXE", None, 0, "no file under e2e/ runs @axe-core/playwright; every journey checkpoint is scanned in the real browser")
for path in axe_files:
    text = strip_comments(read(path) or "")
    for tag in ("wcag2a", "wcag2aa", "wcag21a", "wcag21aa", "wcag22aa"):
        if not re.search(rf"[\"']{tag}[\"']", text):
            report("FAIL", "AXE", path, 1, f"the scan lacks the {tag} tag; WCAG 2.2 AA needs wcag2a, wcag2aa, wcag21a, wcag21aa and wcag22aa")
    for m in re.finditer(r"disableRules\s*\(([^)]*)\)", text):
        if re.search(r"color-contrast|target-size", m.group(1)):
            report("FAIL", "AXE", path, line_of(text, m.start()), "color-contrast and target-size are checked here, in the real browser; they are never switched off")
    if re.search(r"withTags[\s\S]*\.options\s*\(", text):
        report("FAIL", "AXE", path, 1, ".options() after withTags replaces the tags; set the tags in one call and nothing after")
    if re.search(r"withRules\s*\(", text):
        report("FAIL", "AXE", path, 1, "withRules replaces the tags with a rule list; use withTags")

# ------------------------------------------------------------------ .gitignore
gitignore = read(os.path.join(root, ".gitignore")) or ""
if not re.search(r"(?m)^/?(e2e/)?\.auth/?\s*$|^/?e2e/\.auth(/\*+)?\s*$", gitignore):
    report("FAIL", "AUTH", os.path.join(root, ".gitignore"), 1, "e2e/.auth/ is not git-ignored; the saved session holds a sign-in cookie")

# ------------------------------------------------------------------ quarantine list
qpath = os.path.join(root, "e2e", "quarantine.txt")
qtext = read(qpath)
if qtext is not None:
    for number, line in enumerate(qtext.splitlines(), 1):
        line = line.strip()
        if not line or line.startswith("#"):
            continue
        parts = [p.strip() for p in line.split("|")]
        if len(parts) != 3 or not parts[0] or not re.fullmatch(r"https?://\S+", parts[1]) or not re.fullmatch(r"\d{4}-\d{2}-\d{2}", parts[2]):
            report("FAIL", "QUARANTINE", qpath, number, "needs '<test title> | <issue URL> | <deadline YYYY-MM-DD>'")

# ------------------------------------------------------------------ Vitest
for path in [p for p in code if re.fullmatch(r"(vitest|vite)\.config\.[cm]?[jt]s", os.path.basename(p))]:
    text = strip_comments(read(path) or "")
    if os.path.basename(path).startswith("vite.") and not re.search(r"\btest\s*:", text):
        continue
    include = re.search(r"\binclude\s*:\s*\[([^\]]*)\]", text)
    excluded = re.search(r"\bexclude\s*:\s*\[[^\]]*e2e", text)
    if not excluded and not (include and "src/" in include.group(1) and "spec" not in include.group(1)):
        report("FAIL", "VITEST", path, 1, "Vitest's default include collects e2e/*.spec.ts; set include to src/**/*.test.{ts,tsx} and exclude e2e/**")

# ------------------------------------------------------------------ workflows
version = pinned.get("@playwright/test")
for path in files:
    text = read(path) if re.search(r"\.(ya?ml|sh|md|json|ts|mjs|js|Dockerfile)$|Dockerfile$|Makefile$", path) else None
    if not text:
        continue
    for m in re.finditer(r"mcr\.microsoft\.com/playwright(?::v?([0-9][^\s\"'@]*))?", text):
        tag = m.group(1)
        if not tag or not version or not re.fullmatch(rf"{re.escape(version)}-(noble|jammy)", tag):
            report("FAIL", "IMAGE", path, line_of(text, m.start()), f"Playwright image tag {tag!r}; it must be v{version}-noble (or -jammy), the pinned package version")
    for m in re.finditer(r"playwright@(\d+\.\d+\.\d+)", text):
        if version and m.group(1) != version:
            report("FAIL", "IMAGE", path, line_of(text, m.start()), f"playwright@{m.group(1)} differs from the pinned {version}")

for path in workflows:
    text = read(path) or ""
    runs_suite = re.search(r"run-react-e2e-suite|playwright\s+test|run-e2e-environment", text)
    calls_suite = re.findall(r"uses:\s*\./\.github/workflows/([^\s@]+)", text)
    if runs_suite:
        on = re.search(r"(?ms)^on:\s*\n(.*?)(?=^\S)", text)
        block = on.group(1) if on else ""
        if re.search(r"(?m)^on:\s*\[?[^\n]*pull_request", text) or re.search(r"(?m)^\s+pull_request(_target)?\s*:", block):
            report("FAIL", "PRTRIGGER", path, 1, "the browser suite never runs on a pull request: nightly, before a release and by hand; component tests guard pull requests")
        if not re.search(r"(?m)^permissions:\s*\n\s+contents:\s*read", text):
            report("FAIL", "PERMISSIONS", path, 1, "permissions: contents: read at workflow level")
        if re.search(r"--update-snapshots|\s-u(\s|$)", text):
            report("FAIL", "SCREENSHOT", path, 1, "a workflow that rewrites the approved images; updates are made and reviewed by hand")
    if re.search(r"(?m)^\s+release\s*:\s*\n\s+types\s*:", text) or re.search(r"(?m)^on:\s*\[?[^\n]*\brelease\b", text):
        if runs_suite:
            report("FAIL", "RELEASE", path, 1, "release: fires after publication and cannot stop it; the publishing job needs the browser suite")
    publishes = re.search(r"(?m)^\s+(publish|release)[\w-]*\s*:\s*$", text)
    if publishes and calls_suite:
        e2e_jobs = re.findall(r"(?m)^  ([\w-]+):\s*\n(?:    .*\n)*?    uses:\s*\./\.github/workflows/[^\n]*e2e", text)
        needs = re.findall(r"(?m)^\s+needs:\s*(.+)$", text)
        if e2e_jobs and not any(job in " ".join(needs) for job in e2e_jobs):
            report("FAIL", "RELEASE", path, line_of(text, publishes.start()), f"the publishing job does not need {e2e_jobs}; the browser suite must finish before publication")

print(f"checked {len(files)} files: {fails} FAIL, {warns} WARN")
sys.exit(1 if fails else 0)
PY
