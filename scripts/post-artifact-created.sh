#!/bin/bash
# post-artifact-created.sh — PostToolUse hook, matcher: Write|Edit
# Purpose: after a product artifact is written or edited, record it in that
#          product's artifacts/<product>/_manifest.json, per
#          skills/artifact-manifest. Changing an approved artifact sends it back
#          to draft for re-approval (#1288). It records only into a product that
#          exists (`product-state.py init` writes the manifest first), under the
#          project root's artifacts/. Registration happens first; the memory
#          index is updated afterwards, in the background (#1568).
# Contract: JSON on stdin (PostToolUse schema). This hook only records — it
#           never blocks (always exits 0).
set -euo pipefail

# The program is read from fd 3 so the event stays on stdin: passing it as an
# argument exceeds the OS argument limit (128 KB on Linux), and the resulting
# error would not block anything (#1568).
SDLC_SCRIPTS="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export SDLC_SCRIPTS

exec python3 /dev/fd/3 3<<'PYEOF'
import json, os, re, subprocess, sys, datetime, pathlib
sys.dont_write_bytecode = True
sys.path.insert(0, os.environ["SDLC_SCRIPTS"])
from sdlc_project import locate, memory_allowed, read_event, registry_lock, write_atomically

payload = read_event()  # {} for malformed input — fail open, never crash a hook
file_path = payload.get("tool_input", {}).get("file_path", "")
cwd = payload.get("cwd", ".")
# originalFile is the file's text before this Write/Edit (null when Write
# created it). Absent from the payload = unknown, so treat it as changed.
tool_response = payload.get("tool_response") if isinstance(payload.get("tool_response"), dict) else {}
original = tool_response.get("originalFile") if "originalFile" in tool_response else False
if isinstance(original, str):
    original = original.replace("\r\n", "\n")  # the file is read with universal newlines

# The project and the manifest come from the written file's OWN path, never from
# cwd — the file may be written to an absolute path outside cwd (verified by
# live testing).
root, rel_in_project = locate(file_path, cwd) if file_path else (None, None)


def index_in_background():
    """Keep the SDLC memory index in step with the write. ingest.py silently
    ignores paths it does not index. Detached, so a slow indexer can never cost
    the registration; never allowed to block or fail this hook."""
    plugin_root = os.environ.get("CLAUDE_PLUGIN_ROOT", "")
    if not plugin_root or rel_in_project is None or not memory_allowed(root):
        return
    try:
        subprocess.Popen(
            ["bash", f"{plugin_root}/scripts/memory/run.sh",
             f"{plugin_root}/scripts/memory/ingest.py", str(root / rel_in_project)],
            cwd=str(root),
            stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
            start_new_session=True,
            env={**os.environ, "SDLC_MEMORY_REPO_ROOT": str(root)},
        )
    except OSError:
        pass


def done():
    index_in_background()
    print(json.dumps({"continue": True}))
    sys.exit(0)


m = re.match(r"artifacts/([a-z0-9-]+)/([a-z0-9-]+)/(.+)$", rel_in_project or "")
if not m:
    done()  # not a product artifact path — nothing to record

product, phase, rel = m.group(1), m.group(2), m.group(3)
manifest_path = root / "artifacts" / product / "_manifest.json"
if not manifest_path.exists():
    done()  # no such product here: never invent one from a folder name
# Type inference: a single-instance artifact sits directly in the phase dir
# (e.g. strategy/vision-statement.md) -> filename stem is the type. A
# multi-instance artifact lives in a named subdirectory (e.g.
# design/decisions/ADR-001-x.md, ideate/stories/US-014.md) -> the
# subdirectory name (singularized) is the type, so repeated instances share
# one sequence counter instead of each instance's filename becoming its own
# "type" (found by testing: two ADRs previously got sequence 001 each,
# never 001/002, because the per-instance filename was used as the type).
rel_parts = pathlib.Path(rel).parts
if len(rel_parts) > 1:
    subdir = rel_parts[0]
    artifact_type = subdir[:-1] if subdir.endswith("s") else subdir
else:
    artifact_type = pathlib.Path(rel).stem

# The manifest must validate against schemas/sdlc-manifest.schema.json (#1252:
# the earlier minimal shape failed it with 39 errors). Everything an entry
# needs that the path can't tell us comes from the artifact's own frontmatter.
SLUG = re.compile(r"^[a-z0-9]+(-[a-z0-9]+)*$")
SEMVER = re.compile(r"^[0-9]+\.[0-9]+\.[0-9]+$")


def frontmatter(path):
    try:
        text = pathlib.Path(path).read_text(errors="replace")
    except OSError:
        return {}
    if not text.startswith("---"):
        return {}
    end = text.find("\n---", 3)
    if end == -1:
        return {}
    fields = {}
    for line in text[3:end].splitlines():
        mm = re.match(r"^([A-Za-z_][\w-]*):\s*(.*?)\s*$", line)
        if mm:
            fields[mm.group(1)] = mm.group(2).strip().strip("'\"")
    return fields


def traces_to(raw):
    """{kind, ref} from a frontmatter traces_to value, or None. The kind is read
    from the reference's shape; a value that is only a placeholder is no trace."""
    ref = raw.strip().strip("[]").split(",")[0].strip().strip("'\"")
    if not ref or ref.lower() in {"none", "null", "tbd", "requirements"}:
        return None
    if re.match(r"^(D|ADR-?)\d+", ref, re.I):
        kind = "decision"
    elif re.match(r"^[A-Z][a-z0-9]+(?:[A-Z][a-z0-9]+)+$", ref):
        kind = "domain-event"  # PascalCase past-tense names, e.g. SensitivityLevelChanged
    else:
        kind = "requirement"
    return {"kind": kind, "ref": ref}


def fresh_manifest():
    return {
        "_meta": {
            "purpose": f"Registry of every artifact produced for product {product}: what exists, where, its status and what it traces to.",
            "how_to_use": "Artifact entries are maintained by the post-artifact-created hook on every write. Approvals and phase completion are recorded only by scripts/product-state.py, after the user approves. Never edit by hand.",
            "last_updated": "",
            "updated_by": "post-artifact-created hook",
        },
        "product": product,
        "product_slug": product,
        "artifacts": [],
    }


# Read, change and replace the registry as one locked step.
with registry_lock(manifest_path.parent):
    try:
        manifest = json.loads(manifest_path.read_text())
    except Exception:
        manifest = None
    if not isinstance(manifest, dict) or not isinstance(manifest.get("artifacts"), list):
        manifest = fresh_manifest()
    else:
        # Upgrade a manifest written in the pre-#1252 minimal shape, keeping its entries.
        base = fresh_manifest()
        meta = manifest.get("_meta") if isinstance(manifest.get("_meta"), dict) else {}
        upgraded = {
            "_meta": {k: meta.get(k) or base["_meta"][k] for k in base["_meta"]},
            "product": manifest.get("product") or product,
            "product_slug": manifest.get("product_slug") or product,
        }
        # Product state written by scripts/product-state.py is carried over untouched.
        for key in ("problem_statement", "current_phase", "phases"):
            if key in manifest:
                upgraded[key] = manifest[key]
        upgraded["artifacts"] = manifest["artifacts"]
        manifest = upgraded

    now = datetime.date.today().isoformat()
    fm = frontmatter(root / rel_in_project)
    version = fm.get("version", "")
    owner = fm.get("owner", "")
    trace = traces_to(fm.get("traces_to", ""))
    rel_path = f"artifacts/{product}/{phase}/{rel}"
    existing = next((a for a in manifest["artifacts"] if a.get("path") == rel_path), None)

    entry = existing
    if entry is None:
        seq = sum(1 for a in manifest["artifacts"] if a.get("type") == artifact_type) + 1
        entry = {
            "id": f"{product}-{artifact_type}-{seq:03d}",
            "type": artifact_type,
            "path": rel_path,
            "status": "draft",
            "phase": phase,
            "created": now,
        }
        manifest["artifacts"].append(entry)
    # Fields the artifact itself is the source of truth for are refreshed on every
    # write. An APPROVED artifact whose content changed goes back to draft and is
    # marked reopened_on: the user must re-approve it, and product-state.py refuses
    # to complete any later phase until they do (Shafi, #1288). A Write or Edit that
    # leaves the text identical is not a change. superseded_by is left alone.
    try:
        current_text = (root / rel_in_project).read_text(errors="replace")
    except OSError:
        current_text = None
    changed = original is False or original is None or original != current_text
    if entry.get("status") == "approved" and changed:
        entry["status"] = "draft"
        entry.pop("approved_on", None)
        entry["reopened_on"] = now
    entry["version"] = version if SEMVER.match(version) else entry.get("version") or "1.0.0"
    entry["producing_agent"] = owner if SLUG.match(owner) else entry.get("producing_agent") or "unknown"
    if trace:
        entry["traces_to"] = trace
    entry["updated"] = now
    order = ["id", "type", "path", "version", "status", "approved_on", "reopened_on", "superseded_by", "phase",
             "producing_agent", "traces_to", "created", "updated"]
    for i, a in enumerate(manifest["artifacts"]):
        a.setdefault("version", "1.0.0")
        a.setdefault("producing_agent", "unknown")
        a.setdefault("phase", phase)
        a.setdefault("created", a.get("updated") or now)
        a.setdefault("updated", a["created"])
        manifest["artifacts"][i] = {k: a[k] for k in order if k in a}

    manifest["_meta"]["last_updated"] = now
    manifest["_meta"]["updated_by"] = "post-artifact-created hook"
    write_atomically(manifest_path, json.dumps(manifest, indent=2) + "\n")
done()
PYEOF
