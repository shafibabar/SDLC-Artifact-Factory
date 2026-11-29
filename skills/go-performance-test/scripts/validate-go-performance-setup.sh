#!/bin/bash
# validate-go-performance-setup.sh [<product-root>]
#
# Checks a Go product's performance-test setup against go-performance-test
# (decision D048, performance testing of 2026-11-29) before any run. Reads,
# under <product-root> (the Go module root, also the repository root):
#   perf/settings.conf, Makefile, .github/workflows/*.y*ml, scripts/*.sh,
#   every *_test.go file, and artifacts/ (for requirement ids).
# FAIL (exit 1):
#   - perf/settings.conf missing; rounds missing or under 10; no
#     max_increase sec/op line (the product's percentage); a max_increase
#     source that is neither a requirement id nor default-unverified; no
#     release_runner; a limit without a requirement id (NFR-... or SLO-...)
#   - benchstat installed unpinned (@latest, @master, no version) anywhere
#   - an action not pinned to a full 40-character commit SHA
#   - a performance workflow with a paths: or paths-ignore: filter (a required
#     check then stays Pending, and go.mod changes are missed), triggered by
#     release: (that runs after publication), or with continue-on-error / || true
#   - the release job not on a self-hosted runner carrying the release_runner
#     label, or no publishing job that needs the performance job
#   - a benchmark (func Benchmark...) in a file without //go:build perf
#   - a benchmark that mixes b.Loop() with a b.N loop, or a perf benchmark
#     that loops on b.N instead of b.Loop()
#   - the two scripts not copied in; make perf-pr / perf-release missing
# WARN (exit 0): a threshold still default-unverified; a limit's requirement id
#   not found under artifacts/; a pull-request job on a self-hosted runner
#   (GitHub advises against self-hosted runners for public repositories);
#   perf-out/ not in .gitignore; perf targets inside make ci.
# Exit 0 = no FAIL, 1 = at least one FAIL, 2 = usage.
set -uo pipefail
exec python3 -I - "$@" <<'PY'
import glob, os, re, sys

if len(sys.argv) > 2 or (len(sys.argv) == 2 and sys.argv[1].startswith("-")):
    print("usage: validate-go-performance-setup.sh [<product-root>]")
    sys.exit(2)
root = os.path.realpath(sys.argv[1] if len(sys.argv) == 2 else ".")
if not os.path.isfile(os.path.join(root, "go.mod")):
    print(f"usage: no go.mod in {root}")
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
METRICS = ("sec/op", "B/op", "allocs/op")

# --- settings
spath = os.path.join(root, "perf", "settings.conf")
settings = text(spath)
release_runner, limit_ids = "", []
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
            if len(f) < 4 or f[1] not in METRICS:
                fail(where, "max_increase needs <metric> <pct> <source>, metric sec/op, B/op or allocs/op")
            elif f[3] == "default-unverified":
                warn(where, f"the {f[1]} percentage is the skill's default, unverified until measured on the product's own release runner; set it from the product's requirements")
            elif not REQ.fullmatch(f[3]):
                fail(where, f"the {f[1]} percentage needs the requirement id it comes from, or default-unverified")
        elif f[0] == "limit":
            if len(f) < 5 or not REQ.fullmatch(f[4]):
                fail(where, "an absolute limit needs the requirement id that states it; a budget nobody stated is invented")
            else:
                limit_ids.append((where, f[4]))
        elif f[0] in ("added", "removed", "accept") and not line.partition("|")[2].strip():
            fail(where, f"{f[0]} needs a reason after |")
    r = keys.get("rounds")
    try:
        if not r or int(r[-1][1][1]) < 10:
            fail("perf/settings.conf", "rounds must be fixed in advance, at least 10")
    except (IndexError, ValueError):
        fail("perf/settings.conf", "rounds must be a whole number")
    if not any(len(f) > 1 and f[1] == "sec/op" for _, f in keys.get("max_increase", [])):
        fail("perf/settings.conf", "no max_increase sec/op line: the product's percentage is required")
    if keys.get("release_runner") and len(keys["release_runner"][-1][1]) > 1:
        release_runner = keys["release_runner"][-1][1][1]
    else:
        fail("perf/settings.conf", "no release_runner: the release verdict runs on the product team's dedicated self-hosted runner")

art = os.path.join(root, "artifacts")
corpus = ""
for p in glob.glob(os.path.join(art, "**", "*.md"), recursive=True):
    corpus += text(p) or ""
for where, rid in limit_ids:
    if not re.search(r"\b" + re.escape(rid) + r"\b", corpus):
        warn(where, f"{rid} not found under artifacts/: check the requirement states this limit")

# --- benchstat pinning, everywhere it can be installed
files = [os.path.join(root, "Makefile")] + glob.glob(os.path.join(root, ".github", "workflows", "*.y*ml")) + glob.glob(os.path.join(root, "scripts", "*.sh"))
for p in files:
    t = text(p)
    if t is None:
        continue
    for n, line in enumerate(t.splitlines(), 1):
        if "golang.org/x/perf/cmd/benchstat" in line and "install" in line:
            m = re.search(r"benchstat@(\S+)", line)
            v = m.group(1) if m else ""
            if v.startswith("$(") or v.startswith("${"):
                continue
            if not re.fullmatch(r"v0\.0\.0-\d{14}-[0-9a-f]{12}", v):
                fail(f"{rel(p)}:{n}", f"benchstat must be pinned to a pseudo-version (v0.0.0-<date>-<commit>), not {v or 'unversioned'}")
mk = text(os.path.join(root, "Makefile")) or ""
for m in re.finditer(r"^BENCHSTAT_VERSION\s*:?=\s*(\S+)", mk, re.M):
    if not re.fullmatch(r"v0\.0\.0-\d{14}-[0-9a-f]{12}", m.group(1)):
        fail("Makefile", f"BENCHSTAT_VERSION must be a pseudo-version, not {m.group(1)}")

# --- make targets
if not mk:
    fail("Makefile", "missing")
else:
    for t in ("perf-pr", "perf-release"):
        if not re.search(r"^" + t + r"\s*:", mk, re.M):
            fail("Makefile", f"no {t} target")
    ci = re.search(r"^ci\s*:([^\n]*)", mk, re.M)
    if ci and "perf" in ci.group(1):
        warn("Makefile", "a perf target is part of make ci; the comparison is its own job")
for s in ("run-go-performance.sh", "check-go-performance.sh"):
    if not os.path.isfile(os.path.join(root, "scripts", s)):
        fail("scripts/", f"{s} not copied in")
gi = text(os.path.join(root, ".gitignore")) or ""
if "perf-out" not in gi:
    warn(".gitignore", "perf-out/ is not ignored; the runner refuses an untracked perf-out/")

# --- workflows
wfs = glob.glob(os.path.join(root, ".github", "workflows", "*.y*ml"))
perf_wf, release_ok, needs_ok = [], False, False
for p in wfs:
    t = text(p) or ""
    for n, line in enumerate(t.splitlines(), 1):
        m = re.match(r"\s*-?\s*uses:\s*([^\s#]+)", line)
        if m and not m.group(1).startswith("./") and not m.group(1).startswith("docker://"):
            ref = m.group(1).rpartition("@")[2]
            if not re.fullmatch(r"[0-9a-f]{40}", ref):
                fail(f"{rel(p)}:{n}", f"{m.group(1)} is not pinned to a full commit SHA")
    if "perf-pr" in t or "perf-release" in t or "check-go-performance" in t:
        perf_wf.append(p)
        if re.search(r"^\s*(paths|paths-ignore)\s*:", t, re.M):
            fail(rel(p), "paths filter on the performance workflow: a required check stays Pending and go.mod changes are missed")
        if re.search(r"^\s*release\s*:", t, re.M):
            fail(rel(p), "release: trigger runs after the release is published; the publishing job needs the performance job instead")
        if re.search(r"continue-on-error\s*:\s*true|\|\|\s*true", t):
            fail(rel(p), "the verdict's exit status is masked")
        for job in re.split(r"\n  (?=[A-Za-z0-9_-]+:\s*\n)", t):
            if "perf-release" in job:
                ro = re.search(r"runs-on\s*:\s*(.+)", job)
                labels = ro.group(1) if ro else ""
                if "self-hosted" in labels and release_runner and release_runner in labels:
                    release_ok = True
                else:
                    fail(rel(p), f"the release job must run on [self-hosted, {release_runner or '<release_runner>'}], not {labels.strip() or 'nothing'}")
            if "perf-pr" in job:
                ro = re.search(r"runs-on\s*:\s*(.+)", job)
                if ro and "self-hosted" in ro.group(1):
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

# --- benchmark files
for p in glob.glob(os.path.join(root, "**", "*_test.go"), recursive=True):
    if "/perf-out/" in p or "/vendor/" in p:
        continue
    t = text(p) or ""
    if not re.search(r"^func Benchmark", t, re.M):
        continue
    head = t.split("package", 1)[0]
    if not re.search(r"^//go:build\s+.*\bperf\b", head, re.M):
        fail(rel(p), "a benchmark outside a //go:build perf file; benchmarks are selected by the perf build tag")
    for m in re.finditer(r"^func (Benchmark\w+)\(b \*testing\.B\) \{\n(.*?)^\}", t, re.M | re.S):
        body = m.group(2)
        loop = "b.Loop()" in body
        bn = re.search(r"<\s*b\.N\b|range\s+b\.N\b", body)
        if loop and bn:
            fail(f"{rel(p)}:{m.group(1)}", "mixes b.Loop() with a b.N loop: Go accepts it silently and the b.N loop runs untimed")
        elif bn:
            fail(f"{rel(p)}:{m.group(1)}", "loops on b.N; write for b.Loop() (setup untimed, body kept alive, run once per count)")

for line in fails + warns:
    print(line)
print(f"{len(fails)} FAIL, {len(warns)} WARN")
sys.exit(1 if fails else 0)
PY
