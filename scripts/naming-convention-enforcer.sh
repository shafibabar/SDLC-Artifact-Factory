#!/bin/bash
# naming-convention-enforcer.sh — PreToolUse hook, matcher: Write
# Purpose: block creating a new component file whose name doesn't match
#          ^[a-z0-9]+(-[a-z0-9]+)*$ (CLAUDE.md's Naming Conventions).
# Contract: JSON on stdin (PreToolUse schema). Exit 0 to allow, JSON with
#           hookSpecificOutput.permissionDecision:"deny" + reason to block.
# Scope: skills/<name>/SKILL.md (flat — no domain nesting, fixed after live
#        testing confirmed domain-nested skills are not discoverable),
#        agents/<name>.md, commands/<name>.md, scripts/<name>.sh — and only in a
#        project that holds a product (scripts/sdlc_project.py).
set -euo pipefail

# The program is read from fd 3 so the event stays on stdin: passing it as an
# argument exceeds the OS argument limit (128 KB on Linux), and the resulting
# error would not block anything (#1568).
SDLC_SCRIPTS="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export SDLC_SCRIPTS

exec python3 /dev/fd/3 3<<'PYEOF'
import json, os, re, sys
sys.dont_write_bytecode = True
sys.path.insert(0, os.environ["SDLC_SCRIPTS"])
from sdlc_project import product_file, read_event

payload = read_event()  # {} for malformed input — fail open, never crash a hook
file_path = payload.get("tool_input", {}).get("file_path", "")

def allow():
    print(json.dumps({"continue": True}))
    sys.exit(0)

def deny(reason):
    print(json.dumps({
        "hookSpecificOutput": {
            "hookEventName": "PreToolUse",
            "permissionDecision": "deny",
            "permissionDecisionReason": reason,
        }
    }))
    sys.exit(0)

where = product_file(file_path, payload.get("cwd", "."))
if not where:
    allow()  # this project holds no product
inside = "/" + where[1]  # only folders inside the project count

PATTERN = re.compile(r"^[a-z0-9]+(-[a-z0-9]+)*$")

# Extraction is deliberately permissive ([^/]+, not [a-z0-9-]+) — it must
# capture INVALID names too, so the strict PATTERN check below can catch them.
# A restrictive extraction regex would silently let bad names fall through
# as "not in scope" instead of being rejected (caught by live testing).
name = None
m = re.search(r"/skills/([^/]+)/SKILL\.md$", inside)
if m:
    name = m.group(1)
else:
    m = re.search(r"/agents/([^/]+)\.md$", inside)
    if m:
        name = m.group(1)
    else:
        m = re.search(r"/commands/([^/]+)\.md$", inside)
        if m:
            name = m.group(1)
        else:
            m = re.search(r"/scripts/([^/]+)\.sh$", inside)
            if m:
                name = m.group(1)

if name is None:
    allow()  # not a named component file — not in scope

if not PATTERN.match(name):
    deny(f"Component name '{name}' (from {file_path}) does not match ^[a-z0-9]+(-[a-z0-9]+)*$ — lowercase, hyphen-separated only.")

allow()
PYEOF
