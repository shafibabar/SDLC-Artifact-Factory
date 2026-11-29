#!/bin/bash
# run-go-performance.sh --mode pr|release [--old <commit-ish>] [--base <ref>]
#                       [--settings <file>] [--out <dir>] [<module-dir>]
#
# Benchmarks the old and the new code side by side, in this one job, on this
# one machine, alternating round by round (decision D048, performance testing
# of 2026-11-29). The new code is the clean, committed HEAD of <module-dir>
# (default .). The old code is built in a throwaway detached worktree
# (git worktree add -d) of:
#   --old <commit-ish>, when given; otherwise
#   pr:      the merge base of HEAD and --base (default origin/$GITHUB_BASE_REF,
#            or origin/main when that is unset);
#   release: the last release tag before HEAD (git describe --tags --abbrev=0
#            --match <release_tags> HEAD^). With no earlier release tag this is
#            the first release: only the new code is run (old: none) and the
#            verdict checks the absolute limits alone.
# Each round runs, in each tree,
#   go test -run '^$' -bench <bench> -benchmem -count 1 -tags perf
#           [-benchtime <benchtime>] <packages>
# old then new in odd rounds, new then old in even ones, for the fixed number
# of rounds in the settings (at least 10; never raised after a look at the
# result). Settings come from <settings> (default <module-dir>/perf/settings.conf):
#   bench <regexp> | packages <pattern>... | rounds <n> | benchtime <d> |
#   release_tags <glob>   (other keys belong to check-go-performance.sh;
#   a line starting with # is a comment)
# Writes, in <out> (default <module-dir>/perf-out):
#   old.txt, new.txt  the raw go test output, appended round by round
#   go-test.log       stderr of every round
#   run.txt           key=value: mode, old/new commits, rounds, selection, Go
#                     version on each side, machine, runner environment and
#                     name (RUNNER_ENVIRONMENT, RUNNER_NAME; "local" outside
#                     GitHub Actions); written last, status=complete only when
#                     every round finished.
# The worktree is removed on every exit.
# Exit 0 = the run finished (the verdict is check-go-performance.sh's);
#      2 = no result (usage, dirty tree, a round failed, nothing to compare).
set -uo pipefail
exec python3 -I - "$@" <<'PY'
import datetime, os, platform, re, shutil, subprocess, sys, tempfile

def die(message):
    print(f"NO RESULT: {message}")
    sys.exit(2)

args = sys.argv[1:]
opts = {"--mode": "", "--old": "", "--base": "", "--settings": "", "--out": ""}
root = None
while args:
    a = args.pop(0)
    if a in opts:
        if not args:
            die(f"{a} needs a value")
        opts[a] = args.pop(0)
    elif a.startswith("-") or root is not None:
        die(f"unknown argument: {a}")
    else:
        root = a
mode = opts["--mode"]
if mode not in ("pr", "release"):
    die("--mode must be pr or release")
root = os.path.realpath(root or ".")
if not os.path.isfile(os.path.join(root, "go.mod")):
    die(f"no go.mod in {root}")
settings_path = os.path.realpath(opts["--settings"] or os.path.join(root, "perf", "settings.conf"))
out = os.path.realpath(opts["--out"] or os.path.join(root, "perf-out"))

settings = {"bench": ".", "packages": "./...", "rounds": "", "benchtime": "", "release_tags": "v*"}
try:
    lines = open(settings_path, encoding="utf-8").read().splitlines()
except OSError:
    die(f"no settings file: {settings_path}")
for line in lines:
    line = line.strip()
    if not line or line.startswith("#"):
        continue
    key, _, value = line.replace("\t", " ").partition(" ")
    if key in settings:
        settings[key] = value.strip()
try:
    rounds = int(settings["rounds"])
except ValueError:
    die("settings: rounds must be a whole number, fixed in advance (at least 10)")
if rounds < 10:
    die(f"settings: rounds is {rounds}; at least 10 are needed (benchstat's own advice)")
if not settings["bench"]:
    die("settings: bench needs a regular expression")
if settings["benchtime"] and not re.fullmatch(r"\d+(\.\d+)?(ns|us|µs|ms|s|m|h|x)", settings["benchtime"]):
    die("settings: benchtime must look like 1s or 100x")
packages = settings["packages"].split()

def git(*a, cwd=root):
    r = subprocess.run(["git", "-C", cwd] + list(a), capture_output=True, text=True, stdin=subprocess.DEVNULL)
    if r.returncode != 0:
        die(f"git {' '.join(a)} failed: {(r.stderr or r.stdout).strip()}")
    return r.stdout.strip()

top = os.path.realpath(git("rev-parse", "--show-toplevel"))
rel = os.path.relpath(root, top)
if git("status", "--porcelain", "--untracked-files=normal", "--", "."):
    die("uncommitted or untracked changes: the new code must be a commit (commit, or add perf-out/ to .gitignore)")
new = git("rev-parse", "HEAD")

if opts["--old"]:
    old = git("rev-parse", "--verify", opts["--old"] + "^{commit}")
    old_ref = opts["--old"]
elif mode == "pr":
    base = opts["--base"] or ("origin/" + os.environ["GITHUB_BASE_REF"] if os.environ.get("GITHUB_BASE_REF") else "origin/main")
    old = git("merge-base", "HEAD", base)
    old_ref = f"merge-base HEAD {base}"
else:
    r = subprocess.run(["git", "-C", root, "describe", "--tags", "--abbrev=0", "--match", settings["release_tags"], "HEAD^"],
                       capture_output=True, text=True, stdin=subprocess.DEVNULL)
    if r.returncode == 0 and r.stdout.strip():
        old_ref = r.stdout.strip()
        old = git("rev-parse", old_ref + "^{commit}")
    else:
        old, old_ref = "none", "none (first release: no earlier tag matching " + settings["release_tags"] + ")"
if old == new:
    die("the old and the new code are the same commit: nothing to compare")
if old == "none" and mode != "release":
    die("only a release run may have no old code")

def go_version(cwd):
    r = subprocess.run(["go", "env", "GOVERSION"], cwd=cwd, capture_output=True, text=True, stdin=subprocess.DEVNULL)
    if r.returncode != 0:
        die(f"go env GOVERSION failed in {cwd}: {(r.stderr or r.stdout).strip()}")
    return r.stdout.strip()

if os.path.isdir(out):
    shutil.rmtree(out)
os.makedirs(out)
log = open(os.path.join(out, "go-test.log"), "w", encoding="utf-8")
tmp = tempfile.mkdtemp(prefix="perf-old-")
tree = os.path.join(tmp, "old")
status = "failed"
try:
    sides = [("new", root)]
    if old != "none":
        git("worktree", "add", "-d", tree, old)
        old_root = os.path.join(tree, rel)
        if not os.path.isfile(os.path.join(old_root, "go.mod")):
            die(f"the old code has no go.mod at {rel}")
        sides = [("old", old_root), ("new", root)]
    versions = {name: go_version(path) for name, path in sides}
    if len(set(versions.values())) != 1:
        die(f"the two sides would build with different Go versions: {versions} (set GOTOOLCHAIN=local)")
    cmd = ["go", "test", "-run", "^$", "-bench", settings["bench"], "-benchmem", "-count", "1", "-tags", "perf"]
    if settings["benchtime"]:
        cmd += ["-benchtime", settings["benchtime"]]
    cmd += packages
    files = {name: open(os.path.join(out, name + ".txt"), "w", encoding="utf-8") for name, _ in sides}
    started = datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
    cpu = ""
    for i in range(rounds):
        order = sides if i % 2 == 0 else list(reversed(sides))
        for name, path in order:
            r = subprocess.run(cmd, cwd=path, capture_output=True, text=True, stdin=subprocess.DEVNULL)
            files[name].write(r.stdout)
            files[name].flush()
            log.write(f"## round {i + 1} {name} exit {r.returncode}\n{r.stderr}")
            if not cpu:
                m = re.search(r"^cpu: (.+)$", r.stdout, re.M)
                cpu = m.group(1).strip() if m else ""
            if r.returncode != 0:
                tail = (r.stdout + r.stderr).strip().splitlines()[-5:]
                die(f"round {i + 1}, {name} code: go test exited {r.returncode}: " + " / ".join(tail))
        print(f"round {i + 1}/{rounds} done")
    for f in files.values():
        f.close()
    status = "complete"
    run = {
        "mode": mode, "status": status, "old_ref": old_ref, "old_commit": old, "new_commit": new,
        "rounds": rounds, "order": "alternating (odd rounds old first, even rounds new first)",
        "bench": settings["bench"], "packages": " ".join(packages), "tags": "perf",
        "benchtime": settings["benchtime"] or "default", "go": versions["new"],
        "machine": f"{platform.system()} {platform.machine()}; cpu: {cpu or 'unknown'}; logical cpus: {os.cpu_count()}",
        "runner_environment": os.environ.get("RUNNER_ENVIRONMENT", "local"),
        "runner_name": os.environ.get("RUNNER_NAME", "local"),
        "started": started,
        "finished": datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
    }
    with open(os.path.join(out, "run.txt"), "w", encoding="utf-8") as f:
        f.write("".join(f"{k}={v}\n" for k, v in run.items()))
    print(f"Run complete: {rounds} rounds, old {old[:12] if old != 'none' else 'none'} against new {new[:12]}; judge it with check-go-performance.sh")
finally:
    log.close()
    if os.path.isdir(tree):
        subprocess.run(["git", "-C", root, "worktree", "remove", "--force", tree], capture_output=True, stdin=subprocess.DEVNULL)
    shutil.rmtree(tmp, ignore_errors=True)
    subprocess.run(["git", "-C", root, "worktree", "prune"], capture_output=True, stdin=subprocess.DEVNULL)
PY
