#!/usr/bin/env python3
"""
scripts/lint-relationships.py — the P1.7 relationship linter for the
Architecture Review campaign (closes #788, part of P1 #780).

Consumes the NORMALIZED records returned by scripts/arch/manifest.py (never raw
yaml.safe_load — the manifest already ISO-normalizes dates and derives
filesystem facts) and validates the cross-component relationship graph:

  (a) BROKEN skill 'related:' target — every entry in a skill's `related:` list
      must name a real skill.                                 [HARD FAILURE]
  (b) BROKEN agent 'skills:' target — every entry in an agent's `skills:` list
      must name a real skill; AND every agent's `skills:` list must include the
      three mandatory cross-cutting skills glossary-management + methodology-review
      + memory-recall
      (CLAUDE.md Component Frontmatter rule).                  [HARD FAILURE]
  (d) BROKEN file references and names (#1569): commands, agents and hooks may
      only point at agents, skills, commands and plugin files that exist; a hook
      script must be executable; hook matchers must name real tools; an agent's
      `name:` must equal its file name; the phase gate's agent table must list
      exactly the agents; and skill folders, agent, command and shell-script file
      names obey the naming rule. (The naming hook acts only in product
      repositories, so in this repository this check is what enforces the rule.
      Python modules are exempt: they need underscores to be importable.)
                                                              [HARD FAILURE]
  (c) ORPHANS — a skill named by no agent's `skills:` list AND carrying no
      `domain:` field is reported as a WARNING only (it does not fail the lint;
      it informs P4/P5 de-dup + agent-refactor work).         [WARNING]

Exit code: 1 if any HARD FAILURE is found (a, b or d); 0 otherwise
(warnings alone never fail the lint).

Note: cycle detection over `related:` was intentionally removed — see the
"Graph helpers" section below for why acyclicity is not a real requirement for
the `related:` field.

Design constraints (ARCHITECTURE-REVIEW-CAMPAIGN.md §3 — Descriptors are data,
read never run): PURE READ, stdlib only, deterministic (every list sorted).

The check core (run_checks) takes plain records so it is unit-testable with
synthetic skills/agents; main() feeds it the real repo via manifest.py.

Standalone:
    python3 scripts/lint-relationships.py           # human-readable report
    python3 scripts/lint-relationships.py --json     # machine-readable findings
"""

from __future__ import annotations

import json
import os
import re
import sys
from pathlib import Path

# Import the shared manifest library (scripts/arch/manifest.py).
_HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(_HERE / "arch"))

import manifest  # noqa: E402  (path injected above)

MANDATORY_AGENT_SKILLS = ("glossary-management", "methodology-review", "memory-recall")


# ---------------------------------------------------------------------------
# Graph helpers
# ---------------------------------------------------------------------------

# DAG/cycle validation is deferred to the artifact-dependency graph (P2 produces:
#  + P7 depends_on), where acyclicity is a real requirement. 'related:' is a
#  bidirectional cross-reference and is not a DAG.
#
# (Cycle detection over the `related:` field was removed here: because `related:`
#  is a bidirectional see-also link, a normal A<->B pair is inherently a "cycle",
#  so the check produced 267 false positives on the real tree with no real defect
#  behind any of them.)


# ---------------------------------------------------------------------------
# Individual checks (operate on plain records — unit-testable)
# ---------------------------------------------------------------------------

def check_skill_related(skills: list[dict], skill_names: set[str]) -> list[dict]:
    """(a) Broken skill `related:` targets. Returns sorted findings."""
    findings = []
    for s in skills:
        for target in sorted(set(s.get("related") or [])):
            if target not in skill_names:
                findings.append({"skill": s["name"], "target": target})
    findings.sort(key=lambda f: (f["skill"], f["target"]))
    return findings


def check_agent_skills(agents: list[dict], skill_names: set[str]) -> dict:
    """(b) Broken agent `skills:` targets + missing mandatory cross-cutting
    skills. Returns {'broken': [...], 'missing_mandatory': [...]}, both sorted."""
    broken = []
    missing = []
    for a in agents:
        agent_skills = a.get("skills") or []
        for target in sorted(set(agent_skills)):
            if target not in skill_names:
                broken.append({"agent": a["name"], "target": target})
        for mand in MANDATORY_AGENT_SKILLS:
            if mand not in agent_skills:
                missing.append({"agent": a["name"], "missing": mand})
    broken.sort(key=lambda f: (f["agent"], f["target"]))
    missing.sort(key=lambda f: (f["agent"], f["missing"]))
    return {"broken": broken, "missing_mandatory": missing}


def find_orphans(skills: list[dict], agents: list[dict]) -> list[str]:
    """(c) Skills named by no agent's `skills:` list AND carrying no `domain:`.
    WARNING-only. Returns a sorted list of skill names."""
    used = set()
    for a in agents:
        used.update(a.get("skills") or [])
    orphans = [
        s["name"]
        for s in skills
        if s["name"] not in used and not s.get("domain")
    ]
    return sorted(orphans)


def run_checks(skills: list[dict], agents: list[dict]) -> dict:
    """Run every relationship check over the given records and return a result
    dict. `hard_failure` is True iff (a) or (b-broken/missing) fired.

    Note: there is deliberately no cycle check over `related:` — see the
    "Graph helpers" section for why acyclicity is not required for that field."""
    skill_names = {s["name"] for s in skills}

    broken_related = check_skill_related(skills, skill_names)
    agent_res = check_agent_skills(agents, skill_names)
    orphans = find_orphans(skills, agents)

    hard_failure = bool(
        broken_related
        or agent_res["broken"]
        or agent_res["missing_mandatory"]
    )
    return {
        "broken_skill_related": broken_related,
        "broken_agent_skills": agent_res["broken"],
        "agent_missing_mandatory": agent_res["missing_mandatory"],
        "orphans": orphans,
        "counts": {
            "skills": len(skills),
            "agents": len(agents),
            "broken_skill_related": len(broken_related),
            "broken_agent_skills": len(agent_res["broken"]),
            "agent_missing_mandatory": len(agent_res["missing_mandatory"]),
            "orphans": len(orphans),
        },
        "hard_failure": hard_failure,
    }


# ---------------------------------------------------------------------------
# (d) File references and names
# ---------------------------------------------------------------------------

NAME_RE = re.compile(r"^[a-z0-9]+(-[a-z0-9]+)*$")
PLUGIN_NAMESPACE = "sdlc-artifact-factory:"
# Tool names a hook matcher or `if` rule may use (mcp__ tools are also accepted).
# Add a tool here when a hook starts to use it.
KNOWN_TOOLS = frozenset((
    "Agent", "Bash", "Edit", "Glob", "Grep", "MultiEdit", "NotebookEdit", "Read",
    "Skill", "Task", "WebFetch", "WebSearch", "Write",
))
EVENT_MATCHERS = {
    "PreToolUse": KNOWN_TOOLS, "PostToolUse": KNOWN_TOOLS,
    "PermissionRequest": KNOWN_TOOLS, "PermissionDenied": KNOWN_TOOLS,
    "SessionStart": frozenset(("startup", "resume", "clear", "compact")),
    "PreCompact": frozenset(("manual", "auto")),
}
_ROOT_PATH_RE = re.compile(r"\$\{CLAUDE_PLUGIN_ROOT\}\"?/([A-Za-z0-9_<>./-]+)")
_NAMESPACED_RE = re.compile(re.escape(PLUGIN_NAMESPACE) + r"([A-Za-z0-9_-]+)")
_SLASH_COMMAND_RE = re.compile(r"(?<![\w/.}\"-])/(sdlc-[a-z0-9-]+)")
_ONE_NAME = r"\*{0,2}`[A-Za-z0-9_-]+`\*{0,2}"
_INVOKE_RE = re.compile(
    r"\b[Ii]nvoke\s+(?:the\s+)?(" + _ONE_NAME + r"(?:(?:\s*,)?(?:\s+and)?\s+" + _ONE_NAME + r")*)")


def _stems(root: Path, pattern: str) -> set[str]:
    return {p.stem for p in root.glob(pattern)}


def _check_text(root: Path, where: str, text: str, known: dict, findings: list[str]) -> None:
    """Plugin paths, namespaced names and slash commands named in one text."""
    for match in _ROOT_PATH_RE.finditer(text):
        rel = match.group(1).rstrip(".")
        if "<" in rel:  # a placeholder such as agents/<agent-name>.md
            continue
        if not (root / rel).exists():
            findings.append(f"{where}: points at ${{CLAUDE_PLUGIN_ROOT}}/{rel}, which does not exist")
    for name in _NAMESPACED_RE.findall(text):
        if name not in known["agents"] | known["skills"] | known["commands"]:
            findings.append(f"{where}: names {PLUGIN_NAMESPACE}{name}, which is no agent, skill or command")
    for name in _SLASH_COMMAND_RE.findall(text):
        if name not in known["commands"]:
            findings.append(f"{where}: names the command /{name}, which does not exist")


def _check_hooks(root: Path, known: dict, findings: list[str]) -> None:
    path = root / "hooks" / "hooks.json"
    if not path.is_file():
        return
    where = "hooks/hooks.json"
    try:
        events = json.loads(path.read_text(encoding="utf-8")).get("hooks", {})
    except ValueError as exc:
        findings.append(f"{where}: not valid JSON ({exc})")
        return

    def tool_ok(name: str, allowed: frozenset) -> bool:
        return name in allowed or name in ("", "*", ".*") or name.startswith("mcp__")

    for event, entries in events.items():
        for entry in entries:
            allowed = EVENT_MATCHERS.get(event)
            if allowed is not None:
                for token in entry.get("matcher", "").split("|"):
                    if not tool_ok(token, allowed):
                        findings.append(f"{where}: {event} matcher '{token}' matches no known tool or source")
            for handler in entry.get("hooks", []):
                rule = handler.get("if", "")
                if rule and not tool_ok(rule.split("(", 1)[0], KNOWN_TOOLS):
                    findings.append(f"{where}: {event} if-rule '{rule}' names no known tool")
                command = handler.get("command", "")
                for text in (command, handler.get("prompt", "")):
                    _check_text(root, where, text, known, findings)
                for match in _ROOT_PATH_RE.finditer(command):
                    script = root / match.group(1)
                    if script.is_file() and not os.access(script, os.X_OK):
                        findings.append(f"{where}: {match.group(1)} is not executable")


def _check_phase_gate(root: Path, agents: set[str], findings: list[str]) -> None:
    gate = root / "scripts" / "pre-phase-advance.sh"
    if not gate.is_file():
        return
    block = re.search(r"AGENT_PHASE = \{(.*?)\}", gate.read_text(encoding="utf-8"), re.DOTALL)
    if not block:
        findings.append("scripts/pre-phase-advance.sh: no AGENT_PHASE table found")
        return
    listed = set(re.findall(r'"([^"]+)"\s*:', block.group(1)))
    for name in sorted(agents - listed):
        findings.append(f"agents/{name}.md: not in the AGENT_PHASE table of scripts/pre-phase-advance.sh")
    for name in sorted(listed - agents):
        findings.append(f"scripts/pre-phase-advance.sh: AGENT_PHASE lists '{name}', which is no agent")


def _check_names(root: Path, findings: list[str]) -> None:
    named = [(p, p.name) for p in root.glob("skills/*") if p.is_dir()]
    for pattern in ("agents/*.md", "commands/*.md", "scripts/**/*.sh", "skills/*/scripts/**/*.sh"):
        named += [(p, p.stem) for p in root.glob(pattern)]
    for path, name in named:
        if not NAME_RE.match(name):
            findings.append(f"{path.relative_to(root).as_posix()}: name '{name}' does not match {NAME_RE.pattern}")


def check_references(root: Path) -> list[str]:
    """(d) Every broken file reference or bad name under `root`. Sorted; pure."""
    root = Path(root)
    known = {
        "agents": _stems(root, "agents/*.md"),
        "commands": _stems(root, "commands/*.md"),
        "skills": {p.parent.name for p in root.glob("skills/*/SKILL.md")},
    }
    findings: list[str] = []
    for kind in ("commands", "agents"):
        for path in sorted(root.glob(f"{kind}/*.md")):
            where = f"{kind}/{path.name}"
            text = path.read_text(encoding="utf-8")
            _check_text(root, where, text, known, findings)
            if kind == "commands":
                for group in _INVOKE_RE.findall(text):
                    for name in re.findall(r"`([^`]+)`", group):
                        if name not in known["agents"] | known["skills"]:
                            findings.append(f"{where}: invokes '{name}', which is no agent")
            else:
                declared = manifest.parse_frontmatter(text).get("name")
                if declared and declared != path.stem:
                    findings.append(f"{where}: name '{declared}' differs from the file name")
    _check_hooks(root, known, findings)
    _check_phase_gate(root, known["agents"], findings)
    _check_names(root, findings)
    return sorted(set(findings))


# ---------------------------------------------------------------------------
# Reporting
# ---------------------------------------------------------------------------

def _print_report(result: dict) -> None:
    c = result["counts"]
    print("=== lint-relationships (P1.7) ===")
    print(f"skills: {c['skills']}   agents: {c['agents']}")
    print("")

    print(f"(a) broken skill 'related:' targets: {c['broken_skill_related']}")
    for f in result["broken_skill_related"]:
        print(f"    FAIL  {f['skill']} -> related '{f['target']}' is not a real skill")

    print(f"(b) broken agent 'skills:' targets: {c['broken_agent_skills']}")
    for f in result["broken_agent_skills"]:
        print(f"    FAIL  {f['agent']} -> skills '{f['target']}' is not a real skill")
    print(f"    agents missing mandatory cross-cutting skill: {c['agent_missing_mandatory']}")
    for f in result["agent_missing_mandatory"]:
        print(f"    FAIL  {f['agent']} is missing mandatory skill '{f['missing']}'")

    print(f"(c) orphan skills (no agent + no domain) [WARNING]: {c['orphans']}")
    for name in result["orphans"]:
        print(f"    warn  {name}")

    references = result.get("broken_references", [])
    print(f"(d) broken file references and names: {len(references)}")
    for line in references:
        print(f"    FAIL  {line}")

    print("")
    if result["hard_failure"]:
        print("RESULT: FAIL (hard failures present — exit 1)")
    else:
        print("RESULT: PASS (no hard failures; warnings do not fail the lint — exit 0)")


def main(argv: list[str]) -> int:
    skills = manifest.load_skills()
    agents = manifest.load_agents()
    result = run_checks(skills, agents)
    result["broken_references"] = check_references(manifest.REPO_ROOT)
    result["hard_failure"] = result["hard_failure"] or bool(result["broken_references"])
    if "--json" in argv:
        print(json.dumps(result, indent=2, sort_keys=True))
    else:
        _print_report(result)
    return 1 if result["hard_failure"] else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
