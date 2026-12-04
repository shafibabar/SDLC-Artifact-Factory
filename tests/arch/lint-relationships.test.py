#!/usr/bin/env python3
"""
tests/arch/lint-relationships.test.py — contract test for
scripts/lint-relationships.py (P1.7, closes #788).

Two kinds of assertions:

  1. SYNTHETIC records exercise the detectors precisely, independent of the live
     tree — a deliberately broken 'related:' target must be flagged, a
     bidirectional 'related:' pair (A related-> B, B related-> A) must NOT be
     reported as a cycle (that DAG check was removed — 'related:' is inherently
     bidirectional, so acyclicity is not a real requirement for it), and an
     orphan-only dataset must NOT raise a hard failure (orphans are warnings).

  2. REAL-REPO hard checks that are genuinely green today are asserted green: the
     agent-skills contract (every agent 'skills:' entry resolves to a real skill,
     and every agent carries the two mandatory cross-cutting skills). The broken
     'related:' targets the linter finds on the real repo are KNOWN, pre-existing
     findings that P2/P4/P5 will resolve — the test asserts the linter *reports*
     them (non-crashing, deterministic, well-formed) without pretending the tree
     is already clean.

Prints PASS/FAIL lines; exits 0 iff every check passed. Standalone-runnable:
    python3 tests/arch/lint-relationships.test.py
"""

import importlib.util
import json
import subprocess
import sys
import tempfile
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[2]
MODULE_PATH = REPO_ROOT / "scripts" / "lint-relationships.py"


def _load_linter():
    """Import scripts/lint-relationships.py under a private name. The module
    itself injects scripts/arch onto sys.path so `import manifest` resolves."""
    spec = importlib.util.spec_from_file_location("_lint_relationships_under_test", MODULE_PATH)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


passed, failed = 0, []


def check(name, condition):
    global passed
    if condition:
        print(f"PASS: lint-relationships ({name})")
        passed += 1
    else:
        print(f"FAIL: lint-relationships ({name})")
        failed.append(name)


# --- module import -----------------------------------------------------------
check("module file exists", MODULE_PATH.is_file())
L = _load_linter()


# --- helpers to build synthetic records --------------------------------------
def skill(name, related=None, domain=None):
    return {"name": name, "related": related, "domain": domain}


def agent(name, skills):
    return {"name": name, "skills": skills}


# ===========================================================================
# 1. SYNTHETIC detectors
# ===========================================================================

# (a) broken 'related:' target -----------------------------------------------
synth_skills_broken = [
    skill("alpha", related=["beta", "ghost-skill"], domain="design"),
    skill("beta", related=[], domain="design"),
]
res_broken = L.run_checks(synth_skills_broken, agents=[])
check(
    "synthetic broken 'related:' target is detected",
    res_broken["broken_skill_related"] == [{"skill": "alpha", "target": "ghost-skill"}],
)
check(
    "a real 'related:' target ('beta') is NOT flagged",
    all(f["target"] != "beta" for f in res_broken["broken_skill_related"]),
)
check("broken 'related:' target is a hard failure", res_broken["hard_failure"] is True)

# 'related:' cycle detection was intentionally REMOVED ------------------------
# `related:` is a bidirectional see-also link, so a normal A<->B pair is
# inherently "cyclic" and MUST NOT be reported as a defect (the old DAG check
# raised 267 such false positives with no real defect behind any of them).
# Acyclicity is a real requirement only on the artifact-dependency graph
# (P2 produces: + P7 depends_on), which this linter does not build. So a
# bidirectional related: pair must produce NO cycle finding and NO hard failure.
synth_related_pair = [
    skill("aaa", related=["bbb"], domain="x"),
    skill("bbb", related=["aaa"], domain="x"),  # legitimate bidirectional see-also
]
res_pair = L.run_checks(synth_related_pair, agents=[])
check(
    "a bidirectional related: pair (A<->B) is NOT reported as a cycle",
    "cycles" not in res_pair,
)
check(
    "a bidirectional related: pair with valid targets is not a hard failure",
    res_pair["hard_failure"] is False,
)

# (b) synthetic broken agent skill + missing mandatory ------------------------
synth_skills_for_agents = [
    skill("real-skill-one", domain="d"),
    skill("glossary-management", domain="cross-cutting"),
    skill("methodology-review", domain="cross-cutting"),
    skill("memory-recall", domain="cross-cutting"),
]
synth_agents_bad = [
    agent("bad-agent", ["real-skill-one", "not-a-skill"]),  # broken ref + missing all three mandatory
]
res_agent = L.run_checks(synth_skills_for_agents, synth_agents_bad)
check(
    "synthetic broken agent 'skills:' target is detected",
    res_agent["broken_agent_skills"] == [{"agent": "bad-agent", "target": "not-a-skill"}],
)
check(
    "agent missing ALL THREE mandatory cross-cutting skills is flagged three times",
    sorted(f["missing"] for f in res_agent["agent_missing_mandatory"])
    == ["glossary-management", "memory-recall", "methodology-review"],
)
check("broken agent skill / missing mandatory is a hard failure", res_agent["hard_failure"] is True)

synth_agents_good = [
    agent("good-agent", ["real-skill-one", "glossary-management", "methodology-review", "memory-recall"]),
]
res_agent_good = L.run_checks(synth_skills_for_agents, synth_agents_good)
check(
    "a well-formed agent produces no agent-skills findings",
    not res_agent_good["broken_agent_skills"] and not res_agent_good["agent_missing_mandatory"],
)

# (d) orphan is a WARNING, never a hard failure -------------------------------
synth_orphan = [
    skill("used-skill", domain=None),          # used by the agent -> not orphan
    skill("domained-skill", domain="design"),  # has domain -> not orphan even if unused
    skill("true-orphan", domain=None),         # unused + no domain -> orphan
    skill("glossary-management", domain="c"),  # present so the agent stays clean
    skill("methodology-review", domain="c"),
    skill("memory-recall", domain="c"),
]
# The agent is otherwise well-formed (real skills + both mandatory) so the ONLY
# thing under test here is orphan classification, not agent-skills failures.
synth_orphan_agents = [
    agent("some-agent", ["used-skill", "glossary-management", "methodology-review", "memory-recall"]),
]
res_orphan = L.run_checks(synth_orphan, synth_orphan_agents)
check("orphan skill (no agent + no domain) is reported", res_orphan["orphans"] == ["true-orphan"])
check("a skill with a domain is not an orphan", "domained-skill" not in res_orphan["orphans"])
check("a skill used by an agent is not an orphan", "used-skill" not in res_orphan["orphans"])
check("orphans alone do NOT cause a hard failure (exit 0)", res_orphan["hard_failure"] is False)

# fully clean synthetic set ---------------------------------------------------
clean = [
    skill("s-one", related=["s-two"], domain="d"),
    skill("s-two", related=[], domain="d"),
    skill("glossary-management", domain="c"),
    skill("methodology-review", domain="c"),
    skill("memory-recall", domain="c"),
]
clean_agents = [agent("a-one", ["s-one", "glossary-management", "methodology-review", "memory-recall"])]
res_clean = L.run_checks(clean, clean_agents)
check("a fully clean synthetic set has no hard failure", res_clean["hard_failure"] is False)


# ===========================================================================
# 2. REAL-REPO hard checks that are green today
# ===========================================================================
real_skills = L.manifest.load_skills()
real_agents = L.manifest.load_agents()
real = L.run_checks(real_skills, real_agents)

FS_SKILLS = len(list((REPO_ROOT / "skills").glob("*/SKILL.md")))
check(f"real repo skills match skills/*/SKILL.md on disk ({FS_SKILLS}; got {len(real_skills)})", len(real_skills) == FS_SKILLS)
FS_AGENTS = len(list((REPO_ROOT / "agents").glob("*.md")))
check(f"real repo agents match agents/*.md on disk ({FS_AGENTS}; got {len(real_agents)})", len(real_agents) == FS_AGENTS)

# The agent-skills contract IS clean on the real tree — assert it stays so.
check(
    "REAL: every agent 'skills:' entry resolves to a real skill (0 broken)",
    real["broken_agent_skills"] == [],
)
check(
    "REAL: every agent carries glossary-management + methodology-review + memory-recall (0 missing)",
    real["agent_missing_mandatory"] == [],
)

# P2 (Skill Manifest Enrichment) drove the real tree clean: broken 'related:'
# refs 11 -> 0, and orphan skills 48 -> 0 (every skill now authors domain:).
# The real-tree assertions therefore pin the post-P2 invariant — a clean tree is
# NOT a hard failure. The linter's ability to DETECT breakage is unaffected and
# stays covered by the synthetic-fixture checks above, which are untouched.
check(
    "REAL: broken 'related:' findings are well-formed {skill,target} records",
    all(set(f.keys()) == {"skill", "target"} for f in real["broken_skill_related"]),
)
check(
    "REAL: 'related:' cycle detection is removed (no 'cycles' key on the result)",
    "cycles" not in real,
)
check(
    "REAL: P2 complete — 0 broken 'related:' refs, so the run is not a hard failure",
    real["hard_failure"] is False and len(real["broken_skill_related"]) == 0,
)
check(
    "REAL: P2 complete — 0 orphan skills (every skill authors a domain)",
    real["orphans"] == [],
)
check(
    "REAL: counts block agrees with the finding lists",
    real["counts"]["broken_skill_related"] == len(real["broken_skill_related"])
    and real["counts"]["orphans"] == len(real["orphans"]),
)

# --- determinism: two runs over the real tree are byte-identical -------------
real2 = L.run_checks(real_skills, real_agents)
check("REAL: run_checks is deterministic (identical result on re-run)", real == real2)

# --- CLI exit code matches hard_failure --------------------------------------
proc = subprocess.run(
    [sys.executable, str(MODULE_PATH)],
    capture_output=True, text=True, cwd=str(REPO_ROOT),
)
check(
    "CLI exit code is 0 now that the real tree is clean (post-P2)",
    proc.returncode == 0,
)
proc_json = subprocess.run(
    [sys.executable, str(MODULE_PATH), "--json"],
    capture_output=True, text=True, cwd=str(REPO_ROOT),
)
check("CLI --json emits parseable JSON", proc_json.returncode in (0, 1) and proc_json.stdout.strip().startswith("{"))

# --- purity: the linter never writes to the working tree ---------------------
try:
    before = subprocess.run(
        ["git", "-C", str(REPO_ROOT), "status", "--porcelain"],
        capture_output=True, text=True, check=True,
    ).stdout
    L.run_checks(L.manifest.load_skills(), L.manifest.load_agents())
    after = subprocess.run(
        ["git", "-C", str(REPO_ROOT), "status", "--porcelain"],
        capture_output=True, text=True, check=True,
    ).stdout
    check("linter is a pure read (git status unchanged)", before == after)
except Exception as exc:  # pragma: no cover - git absent
    print(f"PASS: lint-relationships (purity check skipped — git unavailable: {exc})")


# ===========================================================================
# 3. FILE REFERENCES AND NAMES (#1569, P09-14) — fixture trees, one fault each
# ===========================================================================
AGENT_MD = "---\nname: {name}\n---\nbody\n"
GOOD_TREE = {
    "agents/domain-modeler.md": AGENT_MD.format(name="domain-modeler"),
    "agents/ux-architect.md": AGENT_MD.format(name="ux-architect"),
    "skills/adr-authoring/SKILL.md": "skill",
    "skills/adr-authoring/scripts/check-adr.sh": "echo",
    "commands/sdlc-go.md": (
        "---\ndescription: go\n---\n"
        "Invoke **`domain-modeler`**, `ux-architect` via `subagent_type: \"sdlc-artifact-factory:<agent-name>\"`.\n"
        "Run `\"${CLAUDE_PLUGIN_ROOT}/scripts/state.py\" status`, read "
        "`${CLAUDE_PLUGIN_ROOT}/skills/<skill>/SKILL.md`, then tell the user to run `/sdlc-go`.\n"
        "`subagent_type: \"sdlc-artifact-factory:domain-modeler\"`; skill sdlc-artifact-factory:adr-authoring.\n"
    ),
    "scripts/state.py": "x = 1\n",
    "scripts/gate.sh": "echo\n",
    "scripts/pre-phase-advance.sh": (
        "AGENT_PHASE = {\n    \"domain-modeler\": \"design\",\n    \"ux-architect\": \"design\",\n}\n"
    ),
    "hooks/hooks.json": json.dumps({"hooks": {
        "SessionStart": [{"matcher": "startup|resume", "hooks": [
            {"type": "command", "command": "\"${CLAUDE_PLUGIN_ROOT}\"/scripts/gate.sh"}]}],
        "PostToolUse": [{"matcher": "Write|Edit", "hooks": [
            {"type": "agent", "if": "Write(**/artifacts/**)",
             "prompt": "Call the Skill tool with skill 'sdlc-artifact-factory:adr-authoring'."}]}],
    }}),
}


def reference_findings(changes):
    """Findings for GOOD_TREE with `changes` applied ({path: text or None})."""
    with tempfile.TemporaryDirectory() as tmp:
        root = Path(tmp)
        for rel, text in {**GOOD_TREE, **changes}.items():
            if text is None:
                continue
            path = root / rel
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(text, encoding="utf-8")
            if path.suffix == ".sh" or rel == "scripts/state.py":
                path.chmod(0o755)
        if changes.get("scripts/gate.sh") == "NOEXEC":
            (root / "scripts/gate.sh").chmod(0o644)
        return L.check_references(root)


def caught(label, changes, *needles):
    found = reference_findings(changes)
    check(f"{label} is reported ({found})",
          any(all(n in f for n in needles) for f in found))


check(f"the fixture tree itself is clean ({reference_findings({})})", reference_findings({}) == [])

command = GOOD_TREE["commands/sdlc-go.md"]
hooks = GOOD_TREE["hooks/hooks.json"]
caught("a command invoking a non-existent agent by name",
       {"commands/sdlc-go.md": command + "Then invoke `ghost-agent`.\n"}, "sdlc-go.md", "ghost-agent")
caught("a command naming a non-existent subagent_type",
       {"commands/sdlc-go.md": command + 'subagent_type: "sdlc-artifact-factory:ghost"\n'}, "ghost")
caught("a command pointing at a non-existent script",
       {"commands/sdlc-go.md": command + 'Run `"${CLAUDE_PLUGIN_ROOT}/scripts/gone.sh"`.\n'}, "scripts/gone.sh")
caught("an agent pointing at a non-existent skill file",
       {"agents/ux-architect.md": AGENT_MD.format(name="ux-architect")
        + "Read `${CLAUDE_PLUGIN_ROOT}/skills/ghost/SKILL.md`.\n"}, "ux-architect.md", "skills/ghost/SKILL.md")
caught("a command pointing at a non-existent command",
       {"commands/sdlc-go.md": command + "Then run `/sdlc-nothing`.\n"}, "/sdlc-nothing")
caught("a hook running a non-existent script",
       {"hooks/hooks.json": hooks.replace("scripts/gate.sh", "scripts/gone.sh")}, "hooks.json", "scripts/gone.sh")
caught("a hook running a script that is not executable", {"scripts/gate.sh": "NOEXEC"}, "gate.sh", "executable")
caught("a hook matcher typo", {"hooks/hooks.json": hooks.replace("Write|Edit", "Wrte|Edit")}, "Wrte")
caught("a hook if-rule typo", {"hooks/hooks.json": hooks.replace("Write(**", "Wrte(**")}, "Wrte")
caught("a hook prompt naming a non-existent skill",
       {"hooks/hooks.json": hooks.replace("factory:adr-authoring", "factory:ghost")}, "ghost")
caught("an agent whose name differs from its file",
       {"agents/ux-architect.md": AGENT_MD.format(name="ux-architekt")}, "ux-architect.md", "ux-architekt")
caught("an agent missing from the phase gate's table",
       {"agents/new-agent.md": AGENT_MD.format(name="new-agent")}, "new-agent", "pre-phase-advance")
caught("a phase gate row for a non-existent agent",
       {"agents/ux-architect.md": None,
        "commands/sdlc-go.md": command.replace(", `ux-architect`", "")}, "ux-architect", "pre-phase-advance")
for label, rel in (("agent file", "agents/Bad_Agent.md"), ("command file", "commands/sdlc_bad.md"),
                   ("script", "scripts/build_release.sh"), ("script in a subfolder", "scripts/sub/Bad.sh"),
                   ("skill-owned script", "skills/adr-authoring/scripts/check_adr.sh"),
                   ("skill folder", "skills/Bad_Skill/SKILL.md")):
    caught(f"a badly named {label}", {rel: AGENT_MD.format(name=Path(rel).stem)}, "name", Path(rel).parts[-2 if rel.endswith("SKILL.md") else -1])
check("a Python module may keep underscores",
      reference_findings({"scripts/shared_module.py": "x = 1\n"}) == [])

check(f"REAL: no broken file references or names ({L.check_references(REPO_ROOT)})",
      L.check_references(REPO_ROOT) == [])


# --- summary -----------------------------------------------------------------
print(f"\n--- Summary: {passed} passed, {len(failed)} failed ---")
if failed:
    print("Failed:")
    for f in failed:
        print(f"  - {f}")
    sys.exit(1)
sys.exit(0)
