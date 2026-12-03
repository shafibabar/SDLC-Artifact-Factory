#!/bin/bash
# check-python-performance.sh --mode pr|release [--settings <file>] [--out <dir>]
#                             [--python <exe>] [--trend <file>] [<project-dir>]
#
# The verdict on one side-by-side run of run-python-performance.sh (decision
# D048, performance testing of 2026-11-29). Reads <out> (default
# <project-dir>/perf-out): run.txt and the per-round pytest-benchmark JSON
# (old-001.json ... new-NNN.json); and the settings (default
# <project-dir>/perf/settings.conf):
#   alpha <a>                                  default 0.05
#   rounds <n>                                 the fixed count: n JSON files a side
#   release_runner <name>                      the dedicated self-hosted runner (release mode)
#   max_increase <pct> <source>                required; the product's percentage for time per
#                                              call; source is a requirement id or default-unverified
#   limit <benchmark> <seconds> <id>           an absolute time limit, only with the requirement
#                                              id that states it (NFR-... or SLO-...)
#   memory_limit <benchmark> <bytes> <id>      a peak-memory limit (tracemalloc, the benchmark's
#                                              extra_info peak_bytes), only with a requirement id
#   added <benchmark> | <reason>               in the new code only: listed, not compared
#   removed <benchmark> | <reason>             in the old code only: listed, not compared
#   accept <benchmark> <max-pct> <old-commit> <YYYY-MM-DD> | <reason>
#                                              a slowdown the product owner accepted for one
#                                              release, against that old commit only (release mode)
# A benchmark is named by pytest-benchmark's "name" (test_parse, test_rank[2000]).
#
# The figure for one round is the mean of that round's per-call times
# (stats.data; product owner, 2026-11-29, as go-performance-test's ns/op);
# each side then has one figure per round. The two samples are
# compared with the two-sided Mann-Whitney U test, as benchstat does, computed
# by scipy.stats.mannwhitneyu in <python> (default <project-dir>/.venv/bin/python,
# else python3): exact when there are no ties and at most 50 rounds a side;
# with ties, the exact permutation distribution when it has at most 200,000
# arrangements, else the normal approximation with tie and continuity
# correction. Significant means p <= alpha / g, where g is the number of
# benchmarks compared (Bonferroni: the chance of any false slowdown in the run
# stays at most alpha; NIST/SEMATECH 7.4.7.3). The change is the median of the
# new rounds' figures against the median of the old (benchstat's centre). A regression is significant AND
# larger than max_increase. A time limit is judged on the new centre (median of the rounds); a memory
# limit on the largest peak_bytes of the new rounds. Peak memory with no
# memory_limit is reported as not gated.
# Verdicts:
#   PASS     no regression, every limit met                          exit 0
#   FAIL     a regression or a limit exceeded                        exit 1 (release)
#   INVALID  missing, empty or unreadable input; status not complete; a mode
#            other than the run's; not exactly the fixed rounds; a benchmark
#            missing from a round, or on one side only and not declared; two
#            benchmarks with one name; rounds or iterations that differ between
#            rounds (not benchmark.pedantic); a JSON file from another commit;
#            two Python versions; a release run that is not on the release
#            runner (self-hosted, named); a limit or threshold without a
#            requirement source; a memory limit on a benchmark that records
#            no peak_bytes; scipy not importable                   exit 2
# --mode pr reports only: PASS and FAIL both exit 0 (INVALID still exits 2).
# --trend appends one CSV line per compared benchmark (trend only; never decides).
# The verdict is also written to <out>/verdict.txt.
set -uo pipefail
exec python3 -I - "$@" <<'PY'
import csv, datetime, json, os, re, statistics, subprocess, sys

lines_out = []
out = None
def say(text=""):
    print(text)
    lines_out.append(text)

def finish(verdict, code, why):
    say(f"Verdict: {verdict} ({why})")
    if out and os.path.isdir(out):
        try:
            with open(os.path.join(out, "verdict.txt"), "w", encoding="utf-8") as f:
                f.write("\n".join(lines_out) + "\n")
        except OSError:
            pass
    sys.exit(code)

def invalid(message):
    say(f"INVALID: {message}")
    finish("INVALID", 2, "nothing is judged; fix the run and run again")

args = sys.argv[1:]
opts = {"--mode": "", "--settings": "", "--out": "", "--python": "", "--trend": ""}
root = None
while args:
    a = args.pop(0)
    if a in opts and args:
        opts[a] = args.pop(0)
    elif a.startswith("-") or root is not None:
        invalid(f"unknown or incomplete argument: {a}")
    else:
        root = a
root = os.path.realpath(root or ".")
out = os.path.realpath(opts["--out"] or os.path.join(root, "perf-out"))
mode = opts["--mode"]
if mode not in ("pr", "release"):
    invalid("--mode must be pr or release")
python = opts["--python"]
if not python:
    venv = os.path.join(root, ".venv", "bin", "python")
    python = venv if os.path.exists(venv) else "python3"

REQ = re.compile(r"(NFR|SLO)-[A-Z0-9]+(-[A-Z0-9]+)*")
spath = os.path.realpath(opts["--settings"] or os.path.join(root, "perf", "settings.conf"))
try:
    slines = open(spath, encoding="utf-8").read().splitlines()
except OSError:
    invalid(f"no settings file: {spath}")
alpha, rounds, release_runner, threshold = 0.05, None, "", None
limits, mem_limits, added, removed, accepts = [], [], {}, {}, []
for n, raw in enumerate(slines, 1):
    line = raw.strip()
    if not line or line.startswith("#"):
        continue
    head, _, reason = line.partition("|")
    f = head.split()
    key, where = f[0], f"settings line {n}"
    try:
        if key == "alpha":
            alpha = float(f[1])
            assert 0 < alpha < 1
        elif key == "rounds":
            rounds = int(f[1])
        elif key == "release_runner":
            release_runner = f[1]
        elif key == "max_increase":
            pct, source = float(f[1]), f[2]
            assert pct >= 0
            if source != "default-unverified" and not REQ.fullmatch(source):
                invalid(f"{where}: the percentage needs a requirement id or default-unverified, not {source}")
            threshold = (pct, source)
        elif key in ("limit", "memory_limit"):
            name, value = f[1], float(f[2])
            assert value > 0
            if len(f) < 4 or not REQ.fullmatch(f[3]):
                invalid(f"{where}: an absolute {'memory ' if key == 'memory_limit' else ''}limit needs the requirement id "
                        "that states it (NFR-... or SLO-...); never an invented budget")
            (limits if key == "limit" else mem_limits).append((name, value, f[3]))
        elif key in ("added", "removed"):
            if not reason.strip():
                invalid(f"{where}: {key} needs a reason after |")
            (added if key == "added" else removed)[f[1]] = reason.strip()
        elif key == "accept":
            name, pct, commit, day = f[1], float(f[2]), f[3], f[4]
            assert re.fullmatch(r"[0-9a-f]{7,40}", commit)
            datetime.date.fromisoformat(day)
            if not reason.strip():
                invalid(f"{where}: accept needs the product owner's reason after |")
            accepts.append((name, pct, commit, day, reason.strip()))
    except (IndexError, ValueError, AssertionError):
        invalid(f"{where} not understood: {raw}")
if rounds is None or rounds < 10:
    invalid("settings: rounds must be fixed in advance, at least 10")
if threshold is None:
    invalid("settings: max_increase <pct> <source> is required (the product's percentage)")

def read(name):
    try:
        return open(os.path.join(out, name), encoding="utf-8").read()
    except OSError:
        invalid(f"{name} is missing in {out}")

run = dict(l.split("=", 1) for l in read("run.txt").splitlines() if "=" in l)
for key in ("mode", "status", "old_commit", "new_commit", "rounds", "python", "runner_environment", "runner_name"):
    if key not in run:
        invalid(f"run.txt has no {key}")
if run["status"] != "complete":
    invalid(f"the run did not finish (status {run['status']})")
if run["mode"] != mode:
    invalid(f"the run was made in {run['mode']} mode; it cannot be judged as {mode}")
if run["rounds"] != str(rounds):
    invalid(f"the run made {run['rounds']} rounds; the settings fix {rounds}")
if mode == "release":
    if run["runner_environment"] != "self-hosted" or not release_runner or run["runner_name"] != release_runner:
        invalid(f"a release verdict runs on the dedicated self-hosted runner {release_runner or '(release_runner not set)'}; "
                f"this run was on {run['runner_environment']} runner {run['runner_name']}")
first = run["old_commit"] == "none"
sides = ["new"] if first else ["old", "new"]

present = sorted(f for f in os.listdir(out) if re.fullmatch(r"(old|new)-\d{3}\.json", f))
expected = sorted(f"{s}-{i:03d}.json" for s in sides for i in range(1, rounds + 1))
if present != expected:
    missing = sorted(set(expected) - set(present))
    extra = sorted(set(present) - set(expected))
    invalid(f"the run must hold exactly {rounds} JSON files a side; missing {missing or 'none'}, unexpected {extra or 'none'}")

# data[side][benchmark] = list of per-round figures; peaks[benchmark] = list of new-side peak_bytes
data = {s: {} for s in sides}
shape, peaks, pyver = {}, {}, set()
for s in sides:
    for i in range(1, rounds + 1):
        fname = f"{s}-{i:03d}.json"
        text = read(fname)
        if not text.strip():
            invalid(f"{fname} is empty")
        try:
            doc = json.loads(text)
            benches = doc["benchmarks"]
            commit = doc["commit_info"]["id"]
            pyver.add(doc["machine_info"]["python_version"])
        except (ValueError, KeyError, TypeError):
            invalid(f"{fname} is not pytest-benchmark JSON")
        if commit != run[f"{s}_commit"]:
            invalid(f"{fname} was measured on commit {commit}, not the {s} commit {run[s + '_commit'][:12]}")
        if not benches:
            invalid(f"{fname} holds no benchmark result")
        names = [b.get("name") for b in benches]
        if len(set(names)) != len(names):
            invalid(f"{fname}: two benchmarks share a name: {sorted(n for n in set(names) if names.count(n) > 1)}")
        for b in benches:
            try:
                st, name = b["stats"], b["name"]
                times = [float(x) for x in st["data"]]
                key = (st["rounds"], st["iterations"])
            except (KeyError, TypeError, ValueError):
                invalid(f"{fname}: benchmark {b.get('name')} has no per-round data")
            if not times:
                invalid(f"{fname}: benchmark {name} has no per-round data")
            if shape.setdefault(name, key) != key:
                invalid(f"{name}: rounds and iterations differ between runs ({shape[name]} and {key}); "
                        "write it with benchmark.pedantic and fixed rounds and iterations")
            data[s].setdefault(name, []).append(statistics.mean(times))
            if s == "new" and "peak_bytes" in (b.get("extra_info") or {}):
                peaks.setdefault(name, []).append(int(b["extra_info"]["peak_bytes"]))
if len(pyver) != 1:
    invalid(f"the rounds ran on different Python versions: {sorted(pyver)}")
for s in sides:
    short = sorted(f"{k} ({len(v)})" for k, v in data[s].items() if len(v) != rounds)
    if short:
        invalid(f"{s} code: every benchmark needs a result in each of the {rounds} rounds: " + ", ".join(short))
new_b = set(data["new"])
if not first:
    old_b = set(data["old"])
    only_new, only_old = sorted(new_b - old_b), sorted(old_b - new_b)
    undeclared = [f"{b} (new code only)" for b in only_new if b not in added] + \
                 [f"{b} (old code only)" for b in only_old if b not in removed]
    if undeclared:
        invalid("benchmark sets differ and are not declared with added/removed in the settings: " + ", ".join(undeclared))
    common = sorted(new_b & old_b)
    if not common:
        invalid("no benchmark exists on both sides")
else:
    only_new, only_old, common = [], [], sorted(new_b)
for name, _, req in limits + mem_limits:
    if name not in new_b:
        invalid(f"a limit names {name} ({req}), which the new code does not measure")
for name, _, req in mem_limits:
    if name not in peaks or len(peaks[name]) != rounds:
        invalid(f"memory limit on {name} ({req}): the benchmark records no peak_bytes in every round "
                "(benchmark.extra_info['peak_bytes'] from tracemalloc)")

g = len(common)
alpha_g = alpha / g
pvalues = {}
if not first:
    SCIPY = r'''
import itertools, json, math, sys
import numpy as np
import scipy
from scipy.stats import PermutationMethod, mannwhitneyu
res = []
for x, y in json.load(sys.stdin):
    n1, n2 = len(x), len(y)
    ties = len(set(x) | set(y)) < n1 + n2
    if len(set(x) | set(y)) == 1:
        res.append([1.0, "all values equal: p = 1, as benchstat"])
        continue
    if not ties and n1 <= 50 and n2 <= 50:
        method, how = "exact", "exact"
    elif ties and n1 <= 25 and n2 <= 25 and math.comb(n1 + n2, n1) <= 200000:
        method, how = PermutationMethod(n_resamples=np.inf), "exact with ties (all arrangements)"
    else:
        method, how = "asymptotic", "normal approximation, tie and continuity corrected"
    r = mannwhitneyu(x, y, alternative="two-sided", method=method, use_continuity=True)
    res.append([float(r.pvalue), how])
print(json.dumps({"scipy": scipy.__version__, "results": res}))
'''
    pairs = [[data["old"][b], data["new"][b]] for b in common]
    try:
        r = subprocess.run([python, "-I", "-c", SCIPY], input=json.dumps(pairs), capture_output=True, text=True)
    except OSError as exc:
        invalid(f"the interpreter {python} could not run: {exc}")
    if r.returncode != 0:
        invalid(f"scipy's Mann-Whitney U test could not run in {python} (pin scipy in the dev group): "
                + (r.stderr.strip().splitlines() or ["no output"])[-1])
    try:
        got = json.loads(r.stdout)
        scipy_version = got["scipy"]
        pvalues = {b: (float(p), how) for b, (p, how) in zip(common, got["results"])}
        assert len(pvalues) == len(common)
    except (ValueError, KeyError, TypeError, AssertionError):
        invalid(f"the significance test gave no readable result: {r.stdout.strip()[:200]}")

def show(x):
    for unit, scale in (("s", 1), ("ms", 1e-3), ("µs", 1e-6), ("ns", 1e-9)):
        if abs(x) >= scale or unit == "ns":
            return f"{x / scale:.4g} {unit}"

say(f"Run: {mode}; old {run['old_commit'][:12]} against new {run['new_commit'][:12]}; {rounds} rounds "
    f"{'of the new code only' if first else 'alternating'}; Python {run['python']}; {run.get('machine', '?')}; "
    f"runner {run['runner_environment']} {run['runner_name']}")
say("Figure per round: the mean of that round's per-call times; centre: the median of the rounds")
if not first:
    say(f"Significance: two-sided Mann-Whitney U (scipy {scipy_version}), alpha {alpha} / {g} benchmarks = {alpha_g:.6g} (Bonferroni)")
say()
say("| Benchmark | Old | New | Change | p | Allowed | Result |")
say("|---|---|---|---|---|---|---|")
pct, source = threshold
regressions, accepted, trend = [], [], []
for b in common:
    new_m = statistics.median(data["new"][b])
    if first:
        say(f"| {b} | none | {show(new_m)} | first release | | | measured |")
        continue
    old_m = statistics.median(data["old"][b])
    d = (new_m / old_m - 1) * 100
    p, how = pvalues[b]
    significant = p <= alpha_g
    if not significant:
        result = "no change (not significant)"
    elif d <= 0:
        result = "faster"
    elif d <= pct:
        result = f"real, within {pct:g}%"
    else:
        acc = [a for a in accepts if a[0] == b and run["old_commit"].startswith(a[2]) and d <= a[1]]
        if acc and mode == "release":
            result = f"ACCEPTED by the product owner {acc[0][3]} (up to {acc[0][1]:g}%)"
            accepted.append(f"{b} {d:+.2f}%: {acc[0][4]}")
        else:
            result = "REGRESSION"
            regressions.append(f"{b} {d:+.2f}% (p={p:.3g}) over {pct:g}% ({source})")
    change = f"{d:+.2f}%" if significant else f"~ ({d:+.2f}%)"
    say(f"| {b} | {show(old_m)} | {show(new_m)} | {change} | p={p:.3g} n={rounds}+{rounds} | {pct:g}% ({source}) | {result} |")
    trend.append([b, f"{old_m:.6g}", f"{new_m:.6g}", f"{d:+.2f}%", f"{p:.3g}", how, result])
for b in only_new:
    say(f"| {b} | none | {show(statistics.median(data['new'][b]))} | not compared | | | added: {added[b]} |")
for b in only_old:
    say(f"| {b} | {show(statistics.median(data['old'][b]))} | none | not compared | | | removed: {removed[b]} |")
methods = sorted({how for _, how in pvalues.values()})
if methods:
    say(f"p computed: {'; '.join(methods)}")

limit_fail = []
if limits or mem_limits or peaks:
    say()
    say("| Limit | Requirement | New | Result |")
    say("|---|---|---|---|")
for name, value, req in limits:
    med = statistics.median(data["new"][name])
    ok = med <= value
    say(f"| {name} time per call <= {show(value)} | {req} | centre {show(med)} | {'met' if ok else 'EXCEEDED'} |")
    if not ok:
        limit_fail.append(f"{name} time per call {show(med)} > {show(value)} ({req})")
gated = {n for n, _, _ in mem_limits}
for name, value, req in mem_limits:
    top = max(peaks[name])
    ok = top <= value
    say(f"| {name} peak memory <= {value:.0f} B | {req} | largest peak {top} B | {'met' if ok else 'EXCEEDED'} |")
    if not ok:
        limit_fail.append(f"{name} peak memory {top} B > {value:.0f} B ({req})")
for name in sorted(set(peaks) - gated):
    say(f"| {name} peak memory | none stated | largest peak {max(peaks[name])} B | not gated (no memory requirement) |")
if not mem_limits and not peaks:
    say()
    say("Memory: not gated (no operation has a stated memory requirement)")

if opts["--trend"]:
    tpath = os.path.realpath(opts["--trend"])
    new_file = not os.path.exists(tpath)
    with open(tpath, "a", encoding="utf-8", newline="") as f:
        w = csv.writer(f)
        if new_file:
            w.writerow(["date", "mode", "old_commit", "new_commit", "python", "runner", "benchmark",
                        "old_median_s", "new_median_s", "change", "p", "p_method", "result"])
        day = datetime.date.today().isoformat()
        for t in trend:
            w.writerow([day, mode, run["old_commit"][:12], run["new_commit"][:12], run["python"], run["runner_name"]] + t)
    say()
    say(f"Trend: {len(trend)} line(s) appended to {tpath} (trend only; it never decides)")

say()
for a in accepted:
    say(f"Accepted slowdown: {a}")
problems = regressions + limit_fail
for p in problems:
    say(f"Problem: {p}")
if first:
    why = "first release: no earlier release to compare; absolute limits only"
    if limit_fail:
        finish("FAIL", 1, why)
    finish("PASS", 0, why)
if problems:
    if mode == "pr":
        finish("FAIL", 0, "report only: a pull request is not blocked; the release run will block if this stays")
    finish("FAIL", 1, "the release is blocked until the slowdown is fixed or the product owner accepts it")
finish("PASS", 0, "no slowdown that is both statistically real and over the product's percentage; every limit met")
PY
