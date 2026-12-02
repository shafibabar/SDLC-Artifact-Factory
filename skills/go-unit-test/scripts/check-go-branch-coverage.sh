#!/bin/bash
# check-go-branch-coverage.sh [--tags <tags>] [--exclusions <file>] [<module-dir>]
#
# Branch gate: runs gobco v1.3.4 -branch once per package of the module and
# requires both outcomes of every condition it measures. gobco itself has no
# threshold and exits 0 when coverage is incomplete.
# Needs `go` and `gobco` on PATH (GOBCO=<path> overrides the gobco binary).
# Left out: files ending _moq.go, files with the generated-code marker, and
# approved entries of --exclusions: <path> | approved YYYY-MM-DD | <reason>
# Not measured by gobco: select; range loops, including zero iterations; boolean
# expressions outside if/for conditions and switch cases; functions without
# conditions. Each package counts only its own tests.
# Do not add -race: gobco's counters are unsynchronised.
# A "no result" (tool failure or unmeasured file) blocks the build. Remedy:
# change the code so it can be measured, or an exception approved by the product
# owner in --exclusions. A package is skipped only when every file in it is
# excepted.
# Test support: production-named files under <module-root>/internal/test/ are left
# out as a class approved by the product owner (no entry needed) and listed on
# every run. The gate fails (exit 1) if a non-test file elsewhere in the module
# imports that folder, or a file in it is package main. Not detected: imports from
# nested modules, and shipped logic copied into the folder that nothing imports.
# Any non-zero exit blocks the build.
# Exit 0 = all measured outcomes seen; 1 = a gap at 90% or below (no waiver), or
# shipped code reaches into test support; 2 = no result for at least one package:
# nothing to waive; 3 = WAIVER-NEEDED: a gap above 90% that blocks until the
# product owner reviews it.
set -uo pipefail
exec python3 -I - "$@" <<'PY'
import datetime, json, os, re, shutil, subprocess, sys, tempfile

PINNED = "1.3.4"

def die(message):
    print(f"NO RESULT: {message}")
    sys.exit(2)

args, opts, root = sys.argv[1:], {"--tags": "", "--exclusions": ""}, None
while args:
    arg = args.pop(0)
    if arg in opts:
        if not args:
            die(f"{arg} needs a value")
        opts[arg] = args.pop(0)
    elif arg.startswith("-") or root is not None:
        die(f"unknown argument: {arg} (usage: [--tags t] [--exclusions f] [module-dir])")
    else:
        root = arg
root = os.path.realpath(root or ".")
if not os.path.isfile(os.path.join(root, "go.mod")):
    die(f"no go.mod in {root}")

approved = {}
if opts["--exclusions"]:
    try:
        lines = open(opts["--exclusions"], encoding="utf-8").read().splitlines()
    except OSError as exc:
        die(f"cannot read exclusions: {exc}")
    for line in lines:
        if not line.strip() or line.lstrip().startswith("#"):
            continue
        parts = [p.strip() for p in line.split("|")]
        date = re.fullmatch(r"approved (\d{4}-\d{2}-\d{2})", parts[1]) if len(parts) == 3 else None
        try:
            datetime.date.fromisoformat(date.group(1) if date else "")
        except ValueError:
            die(f"exclusion not approved or malformed (path | approved YYYY-MM-DD | reason): {line}")
        if not parts[0] or not parts[2]:
            die(f"exclusion needs a path and a reason: {line}")
        approved[os.path.normpath(parts[0])] = parts[2]

gobco = shutil.which(os.environ.get("GOBCO") or "gobco")
if not gobco:
    die("gobco is not installed: go install github.com/rillig/gobco@v" + PINNED)
version = subprocess.run([gobco, "-version"], capture_output=True, text=True).stdout.strip()
if version != PINNED:
    die(f"gobco version is '{version}', the pinned version is {PINNED}")

SUPPORT = "internal/test"

def in_support(rel):
    return rel.replace(os.sep, "/").startswith(SUPPORT + "/")

def test_support(root, module):
    """The approved test-support class: (production files under internal/test, the
    ways shipped code reaches into it). Reads every non-test .go file of this
    module, whatever its build tags; nested modules are not read."""
    listed, shipped = [], []
    target = module + "/" + SUPPORT
    token = re.compile(r'//[^\n]*|/\*.*?\*/|"(?:\\.|[^"\\\n])*"|\'(?:\\.|[^\'\\\n])*\'|`[^`]*`', re.S)
    clause = re.compile(r'[\s;]*import\b\s*(\([^)]*\)|(?:[\w.]+\s*)?(?:"[^"\n]*"|`[^`]*`))')
    for base, dirs, names in os.walk(root):
        dirs[:] = sorted(d for d in dirs if d not in ("vendor", "testdata") and d[0] not in "._"
                         and not os.path.isfile(os.path.join(base, d, "go.mod")))
        for name in sorted(names):
            if not name.endswith(".go") or name.endswith("_test.go") or name[0] in "._":
                continue
            path = os.path.join(base, name)
            rel = os.path.relpath(path, root).replace(os.sep, "/")
            text = open(path, encoding="utf-8-sig", errors="replace").read()
            code = token.sub(lambda m: " " if m.group(0).startswith("/") else m.group(0), text)
            if re.search(r"^//go:build ignore\b", text, re.M):
                continue
            package = re.search(r"^\s*package\s+(\w+)", code, re.M)
            if in_support(rel):
                listed.append(rel)
                if package and package.group(1) == "main":
                    shipped.append(f"{rel}: package main under {SUPPORT}/ can be built and shipped")
                continue
            position = package.end() if package else 0
            while True:
                found = clause.match(code, position)
                if not found:
                    break
                position = found.end()
                for imported in re.findall(r'["`]([^"`\n]*)["`]', found.group(1)):
                    if imported == target or imported.startswith(target + "/"):
                        shipped.append(f"{rel}: imports {imported}")
    return listed, shipped

def check_support(root, module):
    listed, shipped = test_support(root, module)
    if shipped:
        for item in shipped:
            print("  " + item)
        print(f"FAIL: shipped code reaches into {SUPPORT}/, which is excluded as test support only. "
              "Move that code out of the folder. No waiver or exception covers this.")
        sys.exit(1)
    for rel in listed:
        print(f"excluded {rel}: test support (class approved by the product owner)")

found = re.search(r"^module\s+\"?([^\s\"]+)", open(os.path.join(root, "go.mod"), encoding="utf-8").read(), re.M)
if not found:
    die("go.mod has no module line")
check_support(root, found.group(1))

tags = ["-tags", opts["--tags"]] if opts["--tags"] else []
fields = '{{.Dir}}|{{join .GoFiles ","}},{{join .CgoFiles ","}}'
try:
    listed = subprocess.run(["go", "list", *tags, "-f", fields, "./..."],
                            cwd=root, capture_output=True, text=True)
except FileNotFoundError:
    die("go is not installed or not on PATH")
if listed.returncode or not listed.stdout.strip():
    die("go list failed or found no packages: " + listed.stderr.strip())

def unbuilt(root, built):
    """Production files of this module that the build left out: nothing measures them."""
    missing = []
    for base, dirs, names in os.walk(root):
        dirs[:] = sorted(d for d in dirs if d not in ("vendor", "testdata") and d[0] not in "._"
                         and not os.path.isfile(os.path.join(base, d, "go.mod")))
        for name in sorted(names):
            path = os.path.join(base, name)
            rel = os.path.relpath(path, root)
            if (not name.endswith(".go") or name.endswith(("_test.go", "_moq.go")) or name[0] in "._"
                    or path in built or rel in approved or in_support(rel)):
                continue
            head = re.split(r"^package\s", open(path, encoding="utf-8", errors="replace").read(),
                            maxsplit=1, flags=re.M)[0]
            if not re.search(r"^//go:build ignore\b|^// Code generated .* DO NOT EDIT\.\r?$", head, re.M):
                missing.append(rel)
    return missing

def head_of(text):
    return re.split(r"^package\s", text, maxsplit=1, flags=re.M)[0]

def has_condition(text):
    """True when the source holds a construct gobco should have counted."""
    code = re.sub(r'//[^\n]*|/\*.*?\*/|"(?:\\.|[^"\\\n])*"|\'(?:\\.|[^\'\\\n])*\'|`[^`]*`',
                  " ", text, flags=re.S)
    if re.search(r"\bif\b", code) or (re.search(r"\bswitch\b", code) and re.search(r"\bcase\b", code)):
        return True
    for header in re.findall(r"\bfor\b([^{\n]*)\{", code):
        if re.search(r"\brange\b", header):
            continue
        parts = header.split(";")
        if (parts[1] if len(parts) == 3 else header).strip():
            return True
    return False

covered = total = 0
gaps, broken, built_files = [], [], set()
work = tempfile.TemporaryDirectory()
for number, row in enumerate(listed.stdout.strip().splitlines()):
    directory, built = row.split("|")
    rel_dir = os.path.relpath(os.path.realpath(directory), root)
    label = "." if rel_dir == "." else "./" + rel_dir
    if in_support(rel_dir + "/"):
        continue            # listed by check_support
    sources = {}
    for name in filter(None, built.split(",")):
        built_files.add(os.path.join(os.path.realpath(directory), name))
        rel = os.path.normpath(os.path.join(rel_dir, name))
        text = open(os.path.join(directory, name), encoding="utf-8", errors="replace").read()
        if rel in approved:
            print(f"excluded {rel}: approved: {approved[rel]}")
        elif name.endswith("_moq.go"):
            print(f"excluded {rel}: generated mock (by name)")
        elif re.search(r"^// Code generated .* DO NOT EDIT\.\r?$", head_of(text), re.M):
            print(f"excluded {rel}: generated marker")
        else:
            sources[name] = (rel, text)
    if not sources:
        continue
    stats = os.path.join(work.name, f"stats-{number}.json")  # fresh: gobco adds to an old file
    extra = [f"-test=-tags={opts['--tags']}"] if opts["--tags"] else []
    run = subprocess.run([gobco, "-branch", "-stats", stats, *extra, label],
                         cwd=root, capture_output=True, text=True)
    output = run.stdout + run.stderr
    if run.returncode or "Branch coverage:" not in run.stdout:
        reason = [l for l in output.splitlines() if re.match(r"(panic:|# |go test |--- FAIL)", l)
                  or "invalid" in l or "nothing to instrument" in l or "DATA RACE" in l]
        broken.append(f"{label}: gobco gave no result (exit {run.returncode}): "
                      + ("; ".join(reason[:4]) or output.strip()[-300:]))
        continue
    try:
        conditions = json.load(open(stats, encoding="utf-8")) or []
        rows = [(os.path.basename(c["Start"].rsplit(":", 2)[0]), c["Start"].rsplit(":", 2)[1:],
                 c["Code"], int(c["TrueCount"]), int(c["FalseCount"])) for c in conditions]
    except (OSError, ValueError, KeyError, TypeError) as exc:
        broken.append(f"{label}: unreadable gobco statistics: {exc}")
        continue
    for name, (rel, text) in sorted(sources.items()):
        mine = [r for r in rows if r[0] == name]
        if not mine and has_condition(text):
            broken.append(f"{rel}: has conditions but gobco measured none (a custom build tag does this)")
        for _, position, code, true, false in mine:
            total += 2
            covered += (true > 0) + (false > 0)
            missing = [word for word, count in (("true", true), ("false", false)) if not count]
            if missing:
                what = "never evaluated" if len(missing) == 2 else "never " + missing[0]
                gaps.append(f"  {rel}:{':'.join(position)}: '{code}' {what}")

for rel in unbuilt(root, built_files):
    broken.append(f"{rel}: left out of this build by constraints, so unmeasured")

for line in gaps:
    print(line)
print(f"Branch coverage (gobco {PINNED}): {covered}/{total} outcomes")
print("Not measured: select; range loops, including zero iterations; boolean expressions outside "
      "if/for conditions and switch cases; functions without conditions.")
if broken:
    for line in broken:
        print("NO RESULT " + line)
    print("NO RESULT: this blocks the build and there is nothing to waive. Change the code so it "
          "can be measured, or list an exception for the product owner's approval. "
          "Never report statement coverage only.")
    sys.exit(2)
if gaps:
    waivable = covered * 10 > total * 9
    print("FAIL: the gate is 100% of measured branches. "
          + ("Above 90%: the product owner may waive this result after review."
             if waivable else "90% or below: no waiver."))
    sys.exit(3 if waivable else 1)
print(("PASS: every measured outcome was seen" if total else
       "PASS: no measured package holds a condition (0/0 checked against the source)")
      + (f". NOT measured, by approved exception: {', '.join(sorted(approved))}" if approved else ""))
PY
