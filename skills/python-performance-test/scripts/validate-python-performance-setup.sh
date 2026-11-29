#!/bin/bash
# validate-python-performance-setup.sh [<product-root>]
#
# Checks a Python product's performance-test setup against
# python-performance-test (decision D048, performance testing of 2026-11-29)
# before any run. Reads, under <product-root> (the project root, holding
# pyproject.toml and uv.lock; also the repository root):
#   perf/settings.conf, pyproject.toml, uv.lock, Makefile,
#   .github/workflows/*.y*ml, scripts/*.sh, tests/**/*.py, and artifacts/
#   (for requirement ids).
# FAIL (exit 1):
#   - perf/settings.conf missing; rounds missing or under 10; no max_increase
#     line (the product's percentage); a max_increase source that is neither a
#     requirement id nor default-unverified; no release_runner; a limit or
#     memory_limit without a requirement id (NFR-... or SLO-...); added,
#     removed or accept without a reason
#   - pytest, pytest-benchmark or scipy not pinned with == in the dev group, or
#     uv.lock missing or holding another version
#   - the performance marker not registered in [tool.pytest.ini_options]
#   - a tests/benchmarks/ folder; a test using the benchmark fixture outside
#     tests/performance/; a file in tests/performance/ without
#     pytestmark = pytest.mark.performance
#   - a benchmark called without benchmark.pedantic, or pedantic without
#     rounds= and iterations= (rounds then vary between runs); an async test
#     using the benchmark fixture (pytest-benchmark does not await it)
#   - --benchmark-compare-fail, --benchmark-compare or --benchmark-autosave in
#     the Makefile or a workflow (a stored result never decides); xdist (-n) on
#     a performance command; pip install uv without a version
#   - an action not pinned to a full 40-character commit SHA
#   - a performance workflow with a paths: or paths-ignore: filter, triggered by
#     release:, or with continue-on-error / || true
#   - the release job not on a self-hosted runner carrying the release_runner
#     label, or no publishing job that needs the performance job
#   - the two scripts not copied in; make perf-pr / perf-release missing
# WARN (exit 0): a threshold still default-unverified; a requirement id not
#   found under artifacts/; a memory_limit whose test sets no peak_bytes;
#   strict markers off; a pull-request job on a self-hosted runner;
#   perf-out/ or .venv/ not in .gitignore; perf targets inside make ci or test.
# Exit 0 = no FAIL, 1 = at least one FAIL, 2 = usage.
set -uo pipefail
exec python3 -I - "$@" <<'PY'
import glob, os, re, sys

if len(sys.argv) > 2 or (len(sys.argv) == 2 and sys.argv[1].startswith("-")):
    print("usage: validate-python-performance-setup.sh [<product-root>]")
    sys.exit(2)
root = os.path.realpath(sys.argv[1] if len(sys.argv) == 2 else ".")
if not os.path.isfile(os.path.join(root, "pyproject.toml")):
    print(f"usage: no pyproject.toml in {root}")
    sys.exit(2)
fails, warns = [], []
def fail(where, msg): fails.append(f"FAIL: {where}: {msg}")
def warn(where, msg): warns.append(f"WARN: {where}: {msg}")
def rel(p): return os.path.relpath(p, root)
def text(path):
    try:
        return open(path, encoding="utf-8").read()
    except (OSError, UnicodeDecodeError):
        return None

REQ = re.compile(r"(NFR|SLO)-[A-Z0-9]+(-[A-Z0-9]+)*")

# --- settings
settings = text(os.path.join(root, "perf", "settings.conf"))
release_runner, req_ids, mem_names = "", [], []
if settings is None:
    fail("perf/settings.conf", "missing (copy it from the skill's settings template)")
else:
    keys = {}
    for n, raw in enumerate(settings.splitlines(), 1):
        line = raw.strip()
        if not line or line.startswith("#"):
            continue
        f = line.partition("|")[0].split()
        where = f"perf/settings.conf:{n}"
        keys.setdefault(f[0], []).append((where, f))
        if f[0] == "max_increase":
            if len(f) < 3:
                fail(where, "max_increase needs <pct> <source>")
            elif f[2] == "default-unverified":
                warn(where, "the percentage is the skill's default, unverified until measured on the product's own release runner; set it from the product's requirements")
            elif not REQ.fullmatch(f[2]):
                fail(where, "the percentage needs the requirement id it comes from, or default-unverified")
        elif f[0] in ("limit", "memory_limit"):
            if len(f) < 4 or not REQ.fullmatch(f[3]):
                fail(where, f"{f[0]} needs the requirement id that states it; a budget nobody stated is invented")
            else:
                req_ids.append((where, f[3]))
                if f[0] == "memory_limit":
                    mem_names.append((where, f[1]))
        elif f[0] in ("added", "removed", "accept") and not line.partition("|")[2].strip():
            fail(where, f"{f[0]} needs a reason after |")
    r = keys.get("rounds")
    try:
        if not r or int(r[-1][1][1]) < 10:
            fail("perf/settings.conf", "rounds must be fixed in advance, at least 10")
    except (IndexError, ValueError):
        fail("perf/settings.conf", "rounds must be a whole number")
    if not keys.get("max_increase"):
        fail("perf/settings.conf", "no max_increase line: the product's percentage is required")
    if keys.get("release_runner") and len(keys["release_runner"][-1][1]) > 1:
        release_runner = keys["release_runner"][-1][1][1]
    else:
        fail("perf/settings.conf", "no release_runner: the release verdict runs on the product team's dedicated self-hosted runner")

corpus = "".join(text(p) or "" for p in glob.glob(os.path.join(root, "artifacts", "**", "*.md"), recursive=True))
for where, rid in req_ids:
    if not re.search(r"\b" + re.escape(rid) + r"\b", corpus):
        warn(where, f"{rid} not found under artifacts/: check the requirement states this limit")

# --- pins (pyproject.toml dev group and uv.lock)
py = text(os.path.join(root, "pyproject.toml")) or ""
m = re.search(r"^\[dependency-groups\]\s*$(.*?)(?=^\[|\Z)", py, re.M | re.S)
dev = re.search(r"^dev\s*=\s*\[(.*?)\]", m.group(1), re.M | re.S).group(1) if m and re.search(r"^dev\s*=\s*\[", m.group(1), re.M) else ""
reqs = {}
for item in re.findall(r"[\"']([^\"']+)[\"']", dev):
    nm = re.match(r"([A-Za-z0-9_.-]+)", item)
    if nm:
        reqs[nm.group(1).lower().replace("_", "-")] = item
lock = text(os.path.join(root, "uv.lock"))
locked = {}
if lock is None:
    fail("uv.lock", "missing: each tree's environment is built with uv sync --frozen from the lock file")
else:
    for name, version in re.findall(r'^\[\[package\]\]\s*\nname = "([^"]+)"\s*\nversion = "([^"]+)"', lock, re.M):
        locked[name.lower()] = version
for pkg in ("pytest", "pytest-benchmark", "scipy"):
    item = reqs.get(pkg)
    pin = re.fullmatch(r"[A-Za-z0-9_.-]+\s*==\s*([0-9][0-9A-Za-z.]*)", item or "")
    if not pin:
        fail("pyproject.toml", f"{pkg} must be pinned to an exact version in the dev group ({pkg}==x.y.z), not {item or 'absent'}")
    elif lock is not None and locked.get(pkg) != pin.group(1):
        fail("uv.lock", f"{pkg} is {locked.get(pkg, 'absent')} in the lock file, {pin.group(1)} in pyproject.toml: run uv lock")
ini = re.search(r"^\[tool\.pytest\.ini_options\]\s*$(.*?)(?=^\[|\Z)", py, re.M | re.S)
ini = ini.group(1) if ini else ""
mk = re.search(r"^markers\s*=\s*\[(.*?)\]", ini, re.M | re.S)
if not mk or not re.search(r"[\"']performance\s*:", mk.group(1)):
    fail("pyproject.toml", "the performance marker is not registered in [tool.pytest.ini_options] markers")
if not re.search(r"^strict\s*=\s*true|--strict-markers", ini, re.M):
    warn("pyproject.toml", "strict markers are off: a misspelt performance mark would silently select nothing")

# --- test files
if os.path.isdir(os.path.join(root, "tests", "benchmarks")):
    fail("tests/benchmarks", "benchmarks live in tests/performance/, which the coverage gate leaves out (--skip-suite performance)")
perf_dir = os.path.join(root, "tests", "performance")
perf_files = [p for p in glob.glob(os.path.join(perf_dir, "**", "*.py"), recursive=True)
              if re.fullmatch(r"test_.*\.py|.*_test\.py", os.path.basename(p))]
if not perf_files:
    fail("tests/performance", "no benchmark file")
for p in glob.glob(os.path.join(root, "tests", "**", "*.py"), recursive=True):
    t = text(p) or ""
    uses = re.findall(r"^(async\s+)?def (test_\w*)\(([^)]*)\)", t, re.M)
    bench_tests = [(a, n) for a, n, params in uses if re.search(r"\bbenchmark\b", params)]
    inside = os.path.realpath(p).startswith(os.path.realpath(perf_dir) + os.sep)
    if bench_tests and not inside:
        fail(rel(p), "a test using the benchmark fixture outside tests/performance/")
        continue
    if not inside or p not in perf_files:
        continue
    if not re.search(r"^pytestmark\s*=.*pytest\.mark\.performance", t, re.M):
        fail(rel(p), "no module-level pytestmark = pytest.mark.performance (the runner selects -m performance)")
    for a, n in bench_tests:
        if a:
            fail(f"{rel(p)}:{n}", "an async test with the benchmark fixture: pytest-benchmark times the coroutine's creation, never awaits it; use a plain test and asyncio.Runner")
    for n, line in enumerate(t.splitlines(), 1):
        code = line.split("#", 1)[0]
        if re.search(r"\bbenchmark\s*\(", code):
            fail(f"{rel(p)}:{n}", "benchmark(...) lets pytest-benchmark choose the rounds, which then differ between runs; use benchmark.pedantic with rounds= and iterations=")
    for call in re.finditer(r"benchmark\.pedantic\((.*?)\)\s*$", t, re.M | re.S):
        body = call.group(1)
        if "rounds=" not in body or "iterations=" not in body:
            line_no = t[:call.start()].count("\n") + 1
            fail(f"{rel(p)}:{line_no}", "benchmark.pedantic needs rounds= and iterations=, fixed, so every run times the same work")
alltests = "".join(text(p) or "" for p in perf_files)
for where, name in mem_names:
    base = name.split("[", 1)[0]
    fn = re.search(r"^def " + re.escape(base) + r"\(.*?(?=^def |\Z)", alltests, re.M | re.S)
    if not fn or "peak_bytes" not in fn.group(0):
        warn(where, f"{name} sets no extra_info['peak_bytes']; the verdict will refuse the memory limit")

# --- commands: Makefile, workflows, scripts
makefile = text(os.path.join(root, "Makefile")) or ""
wfs = glob.glob(os.path.join(root, ".github", "workflows", "*.y*ml"))
for p in [os.path.join(root, "Makefile")] + wfs:
    t = text(p)
    if t is None:
        continue
    for n, line in enumerate(t.splitlines(), 1):
        code = line.split("#", 1)[0] if p.endswith(("yml", "yaml")) else line
        if re.search(r"--benchmark-(compare-fail|compare|autosave)\b", code):
            fail(f"{rel(p)}:{n}", "a stored pytest-benchmark result never decides; the side-by-side run does (run-python-performance.sh)")
        if re.search(r"\bpip\s+install\s+uv\s*$|\bpip\s+install\s+uv\s+[^=]", code):
            fail(f"{rel(p)}:{n}", "uv installed without a version; pin it (astral-sh/setup-uv with version:)")
        if re.search(r"(perf|performance|benchmark).*\s-n\s*(auto|\d)|\s-n\s*(auto|\d).*(perf|performance|benchmark)", code):
            fail(f"{rel(p)}:{n}", "xdist on a performance command: pytest-benchmark switches itself off under xdist")
if not makefile:
    fail("Makefile", "missing")
else:
    for t in ("perf-pr", "perf-release"):
        if not re.search(r"^" + t + r"\s*:", makefile, re.M):
            fail("Makefile", f"no {t} target")
    for tgt in ("ci", "test"):
        line = re.search(r"^" + tgt + r"\s*:([^\n]*)", makefile, re.M)
        if line and "perf" in line.group(1):
            warn("Makefile", f"a perf target is part of make {tgt}; the comparison is its own job")
for s in ("run-python-performance.sh", "check-python-performance.sh"):
    if not os.path.isfile(os.path.join(root, "scripts", s)):
        fail("scripts/", f"{s} not copied in")
gi = text(os.path.join(root, ".gitignore")) or ""
for entry in ("perf-out", ".venv"):
    if entry not in gi:
        warn(".gitignore", f"{entry}/ is not ignored; the runner refuses an untracked {entry}/")

perf_wf, release_ok, needs_ok = [], False, False
for p in wfs:
    t = text(p) or ""
    for n, line in enumerate(t.splitlines(), 1):
        m = re.match(r"\s*-?\s*uses:\s*([^\s#]+)", line)
        if m and not m.group(1).startswith("./") and not m.group(1).startswith("docker://"):
            ref = m.group(1).rpartition("@")[2]
            if not re.fullmatch(r"[0-9a-f]{40}", ref):
                fail(f"{rel(p)}:{n}", f"{m.group(1)} is not pinned to a full commit SHA")
    if "perf-pr" in t or "perf-release" in t or "check-python-performance" in t:
        perf_wf.append(p)
        if re.search(r"^\s*(paths|paths-ignore)\s*:", t, re.M):
            fail(rel(p), "paths filter on the performance workflow: a required check stays Pending and uv.lock changes are missed")
        if re.search(r"^\s*release\s*:", t, re.M):
            fail(rel(p), "release: trigger runs after the release is published; the publishing job needs the performance job instead")
        if re.search(r"continue-on-error\s*:\s*true|\|\|\s*true", t):
            fail(rel(p), "the verdict's exit status is masked")
        for job in re.split(r"\n  (?=[A-Za-z0-9_-]+:\s*\n)", t):
            ro = re.search(r"runs-on\s*:\s*(.+)", job)
            labels = ro.group(1) if ro else ""
            if "perf-release" in job:
                if "self-hosted" in labels and release_runner and release_runner in labels:
                    release_ok = True
                else:
                    fail(rel(p), f"the release job must run on [self-hosted, {release_runner or '<release_runner>'}], not {labels.strip() or 'nothing'}")
            if "perf-pr" in job and "self-hosted" in labels:
                warn(rel(p), "pull-request reports run on GitHub-hosted runners; a self-hosted runner runs code from pull requests")
for p in wfs:
    t = text(p) or ""
    for wp in perf_wf:
        if p != wp and "./.github/workflows/" + os.path.basename(wp) in t:
            m = re.search(r"^  ([A-Za-z0-9_-]+):\s*\n(?:    .*\n)*?    uses:\s*\./\.github/workflows/" + re.escape(os.path.basename(wp)), t, re.M)
            if m and re.search(r"needs:\s*\[?[^\n]*\b" + re.escape(m.group(1)) + r"\b", t):
                needs_ok = True
if not perf_wf:
    fail(".github/workflows", "no performance workflow (perf-pr and perf-release)")
else:
    if not release_ok and not any("perf-release" in (text(p) or "") for p in perf_wf):
        fail(".github/workflows", "no release job running make perf-release")
    if not needs_ok:
        fail(".github/workflows", "no publishing job needs the performance release job (workflow_call + needs:)")

for line in fails + warns:
    print(line)
print(f"{len(fails)} FAIL, {len(warns)} WARN")
sys.exit(1 if fails else 0)
PY
