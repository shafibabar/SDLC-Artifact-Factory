#!/bin/bash
# check-go-performance.sh --mode pr|release [--settings <file>] [--out <dir>]
#                         [--benchstat <path>] [--trend <file>] [<module-dir>]
#
# The verdict on one side-by-side run of run-go-performance.sh (decision D048,
# performance testing of 2026-11-29). Reads <out> (default <module-dir>/perf-out):
# run.txt, old.txt, new.txt; and the settings (default
# <module-dir>/perf/settings.conf):
#   alpha <a>                               default 0.05
#   rounds <n>                              the fixed count; every benchmark needs n results a side
#   release_runner <name>                   the dedicated self-hosted runner (release mode)
#   max_increase <metric> <pct> <source>    metric sec/op, B/op or allocs/op; sec/op is required;
#                                           source is the requirement id or default-unverified
#   limit <benchmark> <metric> <value> <id> an absolute limit, only with a requirement id
#                                           (NFR-... or SLO-...); value in seconds, bytes or allocations
#   added <benchmark> | <reason>            in the new code only: listed, not compared
#   removed <benchmark> | <reason>          in the old code only: listed, not compared
#   accept <benchmark> <metric> <max-pct> <old-commit> <YYYY-MM-DD> | <reason>
#                                           a slowdown the product owner accepted for one release,
#                                           against that old commit only (release mode)
# Benchmark names are benchstat's, without the -<GOMAXPROCS> suffix
# (BenchmarkEncode/json-8 is Encode/json).
#
# It runs benchstat itself (pinned; --benchstat or the one on PATH):
#   benchstat -format csv -alpha <alpha/g> old.txt new.txt
# (declared added/removed benchmarks are left out of its input first, into
# old.common.txt and new.common.txt)
# where g = compared benchmarks x judged metrics (Bonferroni: the family-wise
# chance of a false slowdown stays at most alpha; NIST/SEMATECH 7.4.7.3; benchstat
# itself applies no correction). A regression is a row benchstat marks
# significant (not ~) whose increase is larger than that metric's max_increase.
# A limit is judged on the new code's median.
# Verdicts:
#   PASS     no regression, every limit met                          exit 0
#   FAIL     a regression or a limit exceeded                        exit 1 (release)
#   INVALID  missing, empty or unreadable input; status not complete; a mode
#            other than the run's; fewer results than the fixed rounds; a
#            benchmark on one side only and not declared; a release run that
#            is not on the release runner (self-hosted, named); a limit or
#            threshold without a requirement source; any benchstat warning
#            other than "all samples are equal" and the geomean note     exit 2
# --mode pr reports only: PASS and FAIL both exit 0 (INVALID still exits 2).
# --trend appends one CSV line per compared row (trend only; never decides).
# The verdict is also written to <out>/verdict.txt.
set -uo pipefail
exec python3 -I - "$@" <<'PY'
import csv, datetime, io, os, re, subprocess, sys

lines_out = []
def say(text=""):
    print(text)
    lines_out.append(text)

def finish(verdict, code, why):
    say(f"Verdict: {verdict} ({why})")
    if out and os.path.isdir(out):
        try:
            open(os.path.join(out, "verdict.txt"), "w", encoding="utf-8").write("\n".join(lines_out) + "\n")
        except OSError:
            pass
    sys.exit(code)

def invalid(message):
    say(f"INVALID: {message}")
    finish("INVALID", 2, "nothing is judged; fix the run and run again")

args = sys.argv[1:]
opts = {"--mode": "", "--settings": "", "--out": "", "--benchstat": "benchstat", "--trend": ""}
root = None
out = None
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

METRICS = ("sec/op", "B/op", "allocs/op")
REQ = re.compile(r"(NFR|SLO)-[A-Z0-9]+(-[A-Z0-9]+)*")
spath = os.path.realpath(opts["--settings"] or os.path.join(root, "perf", "settings.conf"))
try:
    slines = open(spath, encoding="utf-8").read().splitlines()
except OSError:
    invalid(f"no settings file: {spath}")
alpha, rounds, release_runner = 0.05, None, ""
thresholds, limits, added, removed, accepts = {}, [], {}, {}, []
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
            metric, pct, source = f[1], float(f[2]), f[3]
            assert metric in METRICS and pct >= 0
            if source != "default-unverified" and not REQ.fullmatch(source):
                invalid(f"{where}: the {metric} threshold needs a requirement id or default-unverified, not {source}")
            thresholds[metric] = (pct, source)
        elif key == "limit":
            name, metric, value = f[1], f[2], float(f[3])
            assert metric in METRICS
            if len(f) < 5 or not REQ.fullmatch(f[4]):
                invalid(f"{where}: an absolute limit needs the requirement id that states it (NFR-... or SLO-...); never an invented budget")
            limits.append((name, metric, value, f[4]))
        elif key in ("added", "removed"):
            if not reason.strip():
                invalid(f"{where}: {key} needs a reason after |")
            (added if key == "added" else removed)[f[1]] = reason.strip()
        elif key == "accept":
            name, metric, pct, commit, day = f[1], f[2], float(f[3]), f[4], f[5]
            assert metric in METRICS and re.fullmatch(r"[0-9a-f]{7,40}", commit)
            datetime.date.fromisoformat(day)
            if not reason.strip():
                invalid(f"{where}: accept needs the product owner's reason after |")
            accepts.append((name, metric, pct, commit, day, reason.strip()))
    except (IndexError, ValueError, AssertionError):
        invalid(f"{where} not understood: {raw}")
if rounds is None or rounds < 10:
    invalid("settings: rounds must be fixed in advance, at least 10")
if "sec/op" not in thresholds:
    invalid("settings: max_increase sec/op <pct> <source> is required (the product's percentage)")

def read(name):
    try:
        return open(os.path.join(out, name), encoding="utf-8").read()
    except OSError:
        invalid(f"{name} is missing in {out}")

run = dict(l.split("=", 1) for l in read("run.txt").splitlines() if "=" in l)
for key in ("mode", "status", "old_commit", "new_commit", "rounds", "go", "runner_environment", "runner_name"):
    if key not in run:
        invalid(f"run.txt has no {key}")
if run["status"] != "complete":
    invalid(f"the run did not finish (status {run['status']})")
if run["mode"] != mode:
    invalid(f"the run was made in {run['mode']} mode; it cannot be judged as {mode}")
if int(run["rounds"]) != rounds:
    invalid(f"the run made {run['rounds']} rounds; the settings fix {rounds}")
if mode == "release":
    if run["runner_environment"] != "self-hosted" or not release_runner or run["runner_name"] != release_runner:
        invalid(f"a release verdict runs on the dedicated self-hosted runner {release_runner or '(release_runner not set)'}; "
                f"this run was on {run['runner_environment']} runner {run['runner_name']}")
first = run["old_commit"] == "none"

RESULT = re.compile(r"^Benchmark(\S+?)(-\d+)?\s+\d+\s+[0-9.e+-]+ ns/op")
def counts(name):
    text = read(name)
    if not text.strip():
        invalid(f"{name} is empty")
    c = {}
    for l in text.splitlines():
        m = RESULT.match(l)
        if m:
            c[m.group(1)] = c.get(m.group(1), 0) + 1
    if not c:
        invalid(f"{name} holds no benchmark result")
    return c

new_c = counts("new.txt")
old_c = {} if first else counts("old.txt")
for side, c in (("old", old_c), ("new", new_c)):
    short = sorted(f"{k} ({v})" for k, v in c.items() if v != rounds)
    if short:
        invalid(f"{side} code: results per benchmark must equal the fixed {rounds} rounds: " + ", ".join(short))
if not first:
    only_new = sorted(set(new_c) - set(old_c))
    only_old = sorted(set(old_c) - set(new_c))
    undeclared = [f"{b} (new code only)" for b in only_new if b not in added] + [f"{b} (old code only)" for b in only_old if b not in removed]
    if undeclared:
        invalid("benchmark sets differ and are not declared with added/removed in the settings: " + ", ".join(undeclared))
    common = sorted(set(old_c) & set(new_c))
    if not common:
        invalid("no benchmark exists on both sides")
else:
    only_new, only_old, common = [], [], sorted(new_c)

judged = [m for m in METRICS if m in thresholds]
g = len(common) * len(judged)
alpha_g = alpha / g
files = ["new.txt"] if first else ["old.txt", "new.txt"]
if only_new or only_old:
    # benchstat compares only what both sides have; declared one-sided benchmarks
    # are left out of its input (it otherwise warns that geomeans differ).
    keep = set(common)
    for name in files:
        kept = [l for l in read(name).splitlines() if not RESULT.match(l) or RESULT.match(l).group(1) in keep]
        open(os.path.join(out, name.replace(".txt", ".common.txt")), "w", encoding="utf-8").write("\n".join(kept) + "\n")
    files = [f.replace(".txt", ".common.txt") for f in files]
try:
    r = subprocess.run([opts["--benchstat"], "-format", "csv", "-alpha", repr(alpha_g)] + files,
                       cwd=out, capture_output=True, text=True, stdin=subprocess.DEVNULL)
except OSError as exc:
    invalid(f"benchstat could not run: {exc}")
if r.returncode != 0:
    invalid(f"benchstat exited {r.returncode}: {r.stderr.strip()[:300]}")
BENIGN = re.compile(r"^[A-Z]+\d+: (all samples are equal|summaries must be >0 to compute geomean)$")
warnings = [w for w in r.stderr.splitlines() if w.strip() and not BENIGN.match(w.strip())]
if warnings:
    invalid("benchstat warned: " + "; ".join(warnings[:5]))

def show(metric, v):
    try:
        x = float(v)
    except ValueError:
        return v
    if metric != "sec/op":
        return f"{x:g}"
    for unit, scale in (("s", 1), ("ms", 1e-3), ("µs", 1e-6), ("ns", 1e-9)):
        if abs(x) >= scale or unit == "ns":
            return f"{x / scale:.4g} {unit}"

def norm(name):
    return re.sub(r"-\d+$", "", name)

rows, unit = {}, None
for rec in csv.reader(io.StringIO(r.stdout)):
    if not rec or not any(c.strip() for c in rec):
        unit = None
        continue
    if rec[0] == "" and len(rec) > 1 and rec[1] in METRICS:
        unit = rec[1]
        continue
    if unit is None or rec[0] in ("", "geomean"):
        continue
    rows[(norm(rec[0]), unit)] = rec
say(f"Run: {mode}; old {run['old_commit'][:12]} against new {run['new_commit'][:12]}; {rounds} rounds {'of the new code only' if first else 'alternating'}; "
    f"{run['go']}; {run.get('machine', '?')}; runner {run['runner_environment']} {run['runner_name']}")
say(f"Significance: benchstat alpha {alpha} / {g} comparisons = {alpha_g:.6g} (Bonferroni)")
say()
say("| Benchmark | Metric | Old | New | Change | p, n | Allowed | Result |")
say("|---|---|---|---|---|---|---|---|")
regressions, accepted, trend = [], [], []
for b in common:
    for metric in judged:
        rec = rows.get((b, metric))
        if rec is None:
            invalid(f"benchstat gave no {metric} row for {b}")
        if first:
            say(f"| {b} | {metric} | none | {show(metric, rec[1])} | first release | | | measured |")
            continue
        if len(rec) < 7:
            invalid(f"benchstat row for {b} {metric} is incomplete: {rec}")
        old_v, new_v, delta, pcol = rec[1], rec[3], rec[5].strip(), rec[6].strip()
        m = re.search(r"n=(\d+)(?:\+(\d+))?", pcol)
        if not m or int(m.group(1)) != rounds or (m.group(2) and int(m.group(2)) != rounds):
            invalid(f"{b} {metric}: benchstat used {pcol or 'no n'}; the fixed count is {rounds} a side")
        pct, source = thresholds[metric]
        result = "no change (not significant)"
        if delta not in ("~",):
            dm = re.fullmatch(r"([+-]\d+(?:\.\d+)?)%", delta)
            if delta == "0.00%":
                result = "no change"
            elif delta == "?" or not dm:
                invalid(f"{b} {metric}: change not understood: {delta!r}")
            else:
                d = float(dm.group(1))
                if d <= 0:
                    result = "faster" if metric == "sec/op" else "lower"
                elif d <= pct:
                    result = f"real, within {pct:g}%"
                else:
                    acc = [a for a in accepts if a[0] == b and a[1] == metric and run["old_commit"].startswith(a[3]) and d <= a[2]]
                    if acc and mode == "release":
                        result = f"ACCEPTED by the product owner {acc[0][4]} (up to {acc[0][2]:g}%)"
                        accepted.append(f"{b} {metric} {delta}: {acc[0][5]}")
                    else:
                        result = "REGRESSION"
                        regressions.append(f"{b} {metric} {delta} ({pcol}) over {pct:g}% ({source})")
        say(f"| {b} | {metric} | {show(metric, old_v)} | {show(metric, new_v)} | {delta} | {pcol} | {pct:g}% ({source}) | {result} |")
        trend.append([b, metric, old_v, new_v, delta, pcol, result])
for b in only_new:
    say(f"| {b} | all | none | measured | not compared | | | added: {added[b]} |")
for b in only_old:
    say(f"| {b} | all | measured | none | not compared | | | removed: {removed[b]} |")

limit_fail = []
if limits:
    say()
    say("| Limit | Requirement | New median | Result |")
    say("|---|---|---|---|")
for name, metric, value, req in limits:
    rec = rows.get((name, metric))
    if rec is None:
        invalid(f"limit {name} {metric} ({req}): no such benchmark in the new code")
    try:
        med = float(rec[3] if not first else rec[1])
    except (IndexError, ValueError):
        invalid(f"limit {name} {metric}: median not readable")
    ok = med <= value
    say(f"| {name} {metric} <= {show(metric, value)} | {req} | {show(metric, med)} | {'met' if ok else 'EXCEEDED'} |")
    if not ok:
        limit_fail.append(f"{name} {metric} {show(metric, med)} > {show(metric, value)} ({req})")

if opts["--trend"]:
    tpath = os.path.realpath(opts["--trend"])
    new_file = not os.path.exists(tpath)
    with open(tpath, "a", encoding="utf-8", newline="") as f:
        w = csv.writer(f)
        if new_file:
            w.writerow(["date", "mode", "old_commit", "new_commit", "go", "runner", "benchmark", "metric", "old", "new", "change", "p_n", "result"])
        day = datetime.date.today().isoformat()
        for t in trend:
            w.writerow([day, mode, run["old_commit"][:12], run["new_commit"][:12], run["go"], run["runner_name"]] + t)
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
