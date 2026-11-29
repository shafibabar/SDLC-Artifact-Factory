#!/bin/bash
# run-python-performance.sh --mode pr|release [--old <commit-ish>] [--base <ref>]
#                           [--settings <file>] [--out <dir>] [<project-dir>]
#
# Benchmarks the old and the new code side by side, in this one job, on this
# one machine, alternating round by round (decision D048, performance testing
# of 2026-11-29). The new code is the clean, committed HEAD of <project-dir>
# (default .; it holds pyproject.toml and uv.lock). The old code is checked out
# in a throwaway detached worktree (git worktree add -d) of:
#   --old <commit-ish>, when given; otherwise
#   pr:      the merge base of HEAD and --base (default origin/$GITHUB_BASE_REF,
#            or origin/main when that is unset);
#   release: the last release tag before HEAD (git describe --tags --abbrev=0
#            --match <release_tags> HEAD^). With no earlier release tag this is
#            the first release: only the new code is run (old: none) and the
#            verdict checks the absolute limits alone.
# Each tree gets its own environment from its own lock file (uv sync --frozen,
# into the tree's .venv), so the old run imports the old code. Each round runs,
# in each tree, with that tree's interpreter:
#   python -m pytest -m performance --benchmark-only -p no:xdist
#          -p no:cacheprovider -o addopts= -q --benchmark-json <file> tests/performance
# old then new in odd rounds, new then old in even ones, for the fixed number
# of rounds in the settings (at least 10; never raised after a look at the
# result). VIRTUAL_ENV, UV_PROJECT_ENVIRONMENT, PYTEST_ADDOPTS and PYTHONPATH
# are cleared and PYTHONHASHSEED is 0 on both sides.
# Settings come from <settings> (default <project-dir>/perf/settings.conf):
#   rounds <n> | release_tags <glob>   (other keys belong to
#   check-python-performance.sh; a line starting with # is a comment)
# Writes, in <out> (default <project-dir>/perf-out):
#   old-001.json ... new-NNN.json  pytest-benchmark's JSON, one per round and side
#   pytest.log        the output of every round
#   run.txt           key=value: mode, old/new commits, rounds, Python on each
#                     side, uv, machine, runner environment and name
#                     (RUNNER_ENVIRONMENT, RUNNER_NAME; "local" outside GitHub
#                     Actions); written last, status=complete only when every
#                     round finished.
# The worktree is removed on every exit.
# Exit 0 = the run finished (the verdict is check-python-performance.sh's);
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
for name in ("pyproject.toml", "uv.lock"):
    if not os.path.isfile(os.path.join(root, name)):
        die(f"no {name} in {root} (the environments are built from the lock file)")
if not shutil.which("uv"):
    die("uv is not on PATH")
settings_path = os.path.realpath(opts["--settings"] or os.path.join(root, "perf", "settings.conf"))
out = os.path.realpath(opts["--out"] or os.path.join(root, "perf-out"))

settings = {"rounds": "", "release_tags": "v*"}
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

env = {k: v for k, v in os.environ.items()
       if k not in ("VIRTUAL_ENV", "UV_PROJECT_ENVIRONMENT", "PYTEST_ADDOPTS", "PYTHONPATH", "PYTHONHOME")}
env["PYTHONHASHSEED"] = "0"

def git(*a, cwd=root):
    r = subprocess.run(["git", "-C", cwd] + list(a), capture_output=True, text=True, stdin=subprocess.DEVNULL)
    if r.returncode != 0:
        die(f"git {' '.join(a)} failed: {(r.stderr or r.stdout).strip()}")
    return r.stdout.strip()

top = os.path.realpath(git("rev-parse", "--show-toplevel"))
rel = os.path.relpath(root, top)
if git("status", "--porcelain", "--untracked-files=normal", "--", "."):
    die("uncommitted or untracked changes: the new code must be a commit (commit, or add perf-out/ and .venv/ to .gitignore)")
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

def run(cmd, cwd):
    return subprocess.run(cmd, cwd=cwd, env=env, capture_output=True, text=True, stdin=subprocess.DEVNULL)

def prepare(name, path):
    """Build the tree's own environment from its own lock file; return its interpreter."""
    r = run(["uv", "sync", "--frozen"], path)
    if r.returncode != 0:
        die(f"{name} code: uv sync --frozen failed: " + " / ".join((r.stdout + r.stderr).strip().splitlines()[-4:]))
    py = os.path.join(path, ".venv", "bin", "python")
    r = run([py, "-c", "import platform, sys; print(platform.python_version()); print(sys.prefix)"], path)
    if r.returncode != 0:
        die(f"{name} code: its environment has no working interpreter")
    version, prefix = r.stdout.split()[:2]
    if not os.path.realpath(prefix).startswith(os.path.realpath(path) + os.sep):
        die(f"{name} code: its interpreter lives outside its tree ({prefix}); unset UV_PROJECT_ENVIRONMENT")
    return py, version

if os.path.isdir(out):
    shutil.rmtree(out)
os.makedirs(out)
log = open(os.path.join(out, "pytest.log"), "w", encoding="utf-8")
tmp = tempfile.mkdtemp(prefix="perf-old-")
tree = os.path.join(tmp, "old")
try:
    sides = [("new", root)]
    if old != "none":
        git("worktree", "add", "-d", tree, old)
        old_root = os.path.join(tree, rel)
        for name in ("pyproject.toml", "uv.lock"):
            if not os.path.isfile(os.path.join(old_root, name)):
                die(f"the old code has no {name} at {rel}")
        sides = [("old", old_root), ("new", root)]
    pythons = {name: prepare(name, path) for name, path in sides}
    versions = {name: v for name, (_, v) in pythons.items()}
    if len(set(versions.values())) != 1:
        die(f"the two sides would run on different Python versions: {versions}")
    started = datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
    for i in range(rounds):
        order = sides if i % 2 == 0 else list(reversed(sides))
        for name, path in order:
            target = os.path.join(out, f"{name}-{i + 1:03d}.json")
            cmd = [pythons[name][0], "-m", "pytest", "-m", "performance", "--benchmark-only",
                   "-p", "no:xdist", "-p", "no:cacheprovider", "-o", "addopts=", "-q",
                   "--benchmark-json", target, "tests/performance"]
            r = run(cmd, path)
            log.write(f"## round {i + 1} {name} exit {r.returncode}\n{r.stdout}{r.stderr}")
            log.flush()
            if r.returncode != 0:
                tail = (r.stdout + r.stderr).strip().splitlines()[-5:]
                die(f"round {i + 1}, {name} code: pytest exited {r.returncode}: " + " / ".join(tail))
        print(f"round {i + 1}/{rounds} done")
    uv = run(["uv", "--version"], root).stdout.strip()
    run_info = {
        "mode": mode, "status": "complete", "old_ref": old_ref, "old_commit": old, "new_commit": new,
        "rounds": rounds, "order": "alternating (odd rounds old first, even rounds new first)",
        "selection": "-m performance --benchmark-only tests/performance", "python": versions["new"], "uv": uv,
        "machine": f"{platform.system()} {platform.machine()}; {platform.platform()}; logical cpus: {os.cpu_count()}",
        "runner_environment": os.environ.get("RUNNER_ENVIRONMENT", "local"),
        "runner_name": os.environ.get("RUNNER_NAME", "local"),
        "started": started,
        "finished": datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
    }
    with open(os.path.join(out, "run.txt"), "w", encoding="utf-8") as f:
        f.write("".join(f"{k}={v}\n" for k, v in run_info.items()))
    print(f"Run complete: {rounds} rounds, old {old[:12] if old != 'none' else 'none'} against new {new[:12]}; "
          "judge it with check-python-performance.sh")
finally:
    log.close()
    if os.path.isdir(tree):
        subprocess.run(["git", "-C", root, "worktree", "remove", "--force", tree], capture_output=True, stdin=subprocess.DEVNULL)
    shutil.rmtree(tmp, ignore_errors=True)
    subprocess.run(["git", "-C", root, "worktree", "prune"], capture_output=True, stdin=subprocess.DEVNULL)
PY
