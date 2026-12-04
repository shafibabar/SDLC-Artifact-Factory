# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

# SDLC Artifact Factory — Always-On Standards

This file is read on every session. It encodes the non-negotiable rules every agent, skill, command, hook, and script in this plugin must follow.

---

## Session Startup

**Every session begins with these three steps — no exceptions:**

1. Read `sdlc-context.json` — this restores full project context, build position, decisions, and tech stack.
2. Check the build checklist in `.sdlc-memory/tree/self/build_checklist/` (migrated out of `sdlc-context.json` — see Context File Maintenance) — find the first incomplete item (`complete` and `deferred` are not incomplete). That is where work continues.
3. If Shafi has not said "go" on the next chunk — do not build. Discuss the plan, get approval, then build.

**Resume here:** `discovery/fresh-eyes/HANDOFF.md` says where the work is. Read it first.

**Campaigns (decisions D050, 2026-12-04):** the **Fresh-Eyes Refactor** (2026-10-11 →) augments each skill with the `research/` library where it applies and restructures it to the folder spec in § Skill Authoring. Waves 1 to 3 and the agent pass are merged; **skill waves 4 to 9 are parked**. Now: the synthesis follow-through (parent #1566).

**Architecture Review campaign: closing.** Finish the four remaining agents (#1570), then close it; its parents P6 to P9 are dropped. The model it introduced (enriched **manifests** = frontmatter, a derived **catalog**, a consistency **linter**) stays and is described below. Record: `ARCHITECTURE-REVIEW-CAMPAIGN.md` and the `architecture_review_campaign` block in `sdlc-context.json`.

---

## Common Commands

```bash
# Governance gate (run before every PR — exits non-zero on any blocking failure)
bash scripts/lint-all.sh

# Tests. The FULL suite (no arguments) makes PAID model calls; so do the skills, agents, commands and hooks tests
bash tests/run-smoke-tests.sh scripts schemas arch     # everything that is free (what CI runs)
bash tests/run-smoke-tests.sh                          # full suite (paid)
bash tests/run-smoke-tests.sh arch                     # governance gate only
bash tests/run-smoke-tests.sh --skill <name>           # one skill + its owning agents
bash tests/run-smoke-tests.sh --agent <name>           # one agent acceptance test
bash tests/run-smoke-tests.sh --changed [ref]          # tests for every file changed since ref (default: HEAD)
bash tests/run-smoke-tests.sh --changed --list         # show what would run, and run nothing

# Skill folder spec + evals (Fresh-Eyes)
python3 scripts/lint-skill-layout.py [--skill <name>]  # folder-spec linter (blocking in the gate)
python3 scripts/lint-portability.py [<script>...]      # shell constructs that fail or silently differ on stock macOS (blocking in the gate)
python3 scripts/arch/migrate-skill-layout.py <name>    # dry-run a skill's move into the spec; add --apply
bash tests/run-skill-evals.sh <name>                   # a skill's evals: every case passes AND beats the no-plugin baseline

# Rebuild derived catalog (required after any frontmatter change)
python3 scripts/arch/build-catalog.py
# Verify catalog is current without rebuilding
python3 scripts/arch/build-catalog.py --check

# Validate skills against the authoring-standards rubric (--all is a blocking gate step)
bash scripts/validate-skill-structure.sh skills/<name>/SKILL.md
bash scripts/validate-skill-structure.sh --all

# Skill-refactor workflow (uses .claude/commands/ slash commands in sequence)
# /plan-start → /plan-exit → /exec-start → /exec-complete
# /exec-start creates the issue-NNN branch; /exec-complete closes it and opens the PR.

# Memory engine — install the optional search libraries (only on request), or index a file
bash scripts/memory/bootstrap.sh
bash scripts/memory/run.sh scripts/memory/ingest.py <file-path>
```

---

## Who Shafi Is

Shafi Babar is the sole operator (Han Solo). He is a Product Manager — not a programmer. He provides the problem statement, reviews artifacts, and approves each chunk of work. Claude Code does all engineering. Every artifact must be reviewable by a PM without IDE tooling.

---

## What This Plugin Does

Takes a problem statement and drives a product through eight phases, producing real artifacts at every stage:

```
Strategy → Ideate → Design → Implement → Data → Quality → Deploy → Customer Validation
```

Each phase has defined inputs, outputs, and applicable methodologies. Phase gates are enforced. Nothing advances without passing validation.

---

## Working in This Repository

This repository **is the plugin itself** — component definitions in Markdown plus JSON configuration, plus (from Chunk 19 onward) real, executable commands, hooks, and scripts. Skills and agents have no build step or test suite (they are prose consumed by Claude). Commands, hooks, and scripts are real Claude Code mechanics and are tested by actually invoking them, not just read for coherence. The `go`/`npm` permissions in `settings.json` are for code the plugin *generates* for a product, not for this repo. Auto-discovery is real and was verified by loading this repo as a session plugin (`claude --plugin-dir`) and inspecting its component inventory (`claude plugin details`): `commands/*.md`, `agents/<name>.md` (flat, one file per agent — no subdirectory), `skills/<name>/SKILL.md` (flat, no domain nesting), and `hooks/hooks.json` are found by Claude Code without any manifest wiring. Every hook and every backing script in `scripts/` was individually triggered with a real (or synthetic) input and its outcome verified — not just read for coherence; this caught 3 real bugs (see `sdlc-context.json` decision D015) that a read-only review missed. Skills were originally domain-nested (`skills/<domain>/<name>/SKILL.md`) and were confirmed **not discoverable** in that shape — fixed by flattening (decision D016). Domain grouping survives only as a logical tag, not a filesystem path — see `sdlc-context.json`'s `skill_domains`. `.claude-plugin/plugin.json`'s `components` map is documentation for humans, not something Claude Code reads.

**Layout:**

```
.claude-plugin/plugin.json        Plugin manifest — name/version/metadata only (see note above)
sdlc-context.json                 Factory memory — build checklist, decisions, open questions
CLAUDE.md                         This file — always-on standards
INVESTIGATION.md                  GitHub Project field-ID reference — read before editing scripts/github-project/ghp/config.py; re-run the queries inside if the board schema changes
settings.json                     Permissions and env vars for this repo's own Claude Code session
.claude/commands/                 Internal session commands for the skill-refactor campaign (plan-start, plan-exit, exec-start, exec-complete, skill-refactor) — NOT the plugin's user-facing commands; backed by scripts/github-project/
skills/<name>/SKILL.md            One skill per directory, flat — domain is a tag (sdlc-context.json), not a path
agents/<name>.md                  One flat file per agent — auto-discovered, verified
commands/<name>.md                One real slash command per file — auto-discovered, verified
hooks/hooks.json                  All hook bindings in one file — auto-discovered
scripts/                          Shell scripts backing command-type hooks and command prompts
scripts/github-project/           Python scripts (plan_start.py, exec_start.py, exec_complete.py, etc.) invoked by .claude/commands/ to manage GitHub Project board state during skill refactors
schemas/sdlc-config.schema.json   Formalizes sdlc-config-management's shape — Draft 2020-12, tested
schemas/sdlc-manifest.schema.json Formalizes artifact-manifest's per-product instance shape — tested
schemas/{skill,agent,command,hook,workflow}.schema.json  Component-frontmatter contracts (Arch Review P1) — validated by the governance gate
scripts/arch/manifest.py          Shared frontmatter parser (Arch Review P1) — imported by the linters and (P3) the catalog
scripts/lint-manifests.py lint-relationships.py lint-duplication.py  The consistency linters (Arch Review P1)
scripts/lint-skill-layout.py      Folder-spec linter (Fresh-Eyes A3) — entry file, allowed folders, no empty dirs, reachability, relative pointers
scripts/lint-portability.py       Shell-portability linter (#1510) — flags constructs that work on Linux but fail or silently differ on stock macOS (Bash 3.2, BSD sed/awk/grep)
scripts/arch/migrate-skill-layout.py  Moves a skill's files into the folder spec and rewrites broken pointers (Fresh-Eyes A5) — dry-run by default
evals/<skill>/<case>/             Per-skill eval suites for `claude plugin eval` (prompt.md + graders/) — at the ROOT, never inside skills/
tests/run-skill-evals.sh          Runs one skill's evals and applies the verdict: all cases pass AND positive delta vs the no-plugin baseline
scripts/record-eval-run.py        Called by the eval runner: posts each run to the issue named by the `issue-<number>-…` branch (started, then the result) — never changes the verdict
discovery/fresh-eyes/             Fresh-Eyes campaign findings + resume pointer (on main)
scripts/arch/build-catalog.py     Derives generated/catalog.json from component frontmatter (Arch Review P3)
generated/catalog.json            The derived component catalog — committed, deterministic, gated on staleness
scripts/lint-all.sh               The governance gate — run by tests/run-smoke-tests.sh (arch) and .github/workflows/governance.yml
scripts/classify-changes.sh       Decides from the changed files how much CI a pull request needs
requirements-dev.txt, SETUP.md    Python packages for the gate and tests; setting up a new machine
ARCHITECTURE-REVIEW-CAMPAIGN.md   Charter of the Architecture Review campaign (closing, D050)
bin/, .mcp.json, .lsp.json        Deferred — empty placeholders
research/<domain-cluster>/        Book-derived reference material informing future skill/agent refactors — not a Skill/Agent/Command itself, just source material consulted during a refactor session
```

**Build workflow:**

- One chunk = one feature branch = one PR to `main`. Branch names follow `feature/<n>-<chunk-description>` (e.g. `feature/11-test-engineering-skills-and-test-strategist-agent`).
- **Skill refactors use a different branch pattern**: `issue-NNN-<description>` (e.g. `issue-406-deep-rebuild-react-observability`, `issue-424-test-engineering-rebuild`). These are created and managed by the `.claude/commands/` skill-refactor workflow (`/exec-start`, `/exec-complete`), not manually.
- In the change's own pull request (see § Work Record): update the build-checklist entry under `.sdlc-memory/tree/self/build_checklist/` and reindex it, update `sdlc-context.json`'s `_meta.last_updated`/`updated_by` if that file changed, and add a dated entry to `CHANGELOG.md` under `[Unreleased]` (Added/Changed/etc.) with the PR number.
- A chunk typically delivers one skill domain directory plus its owning agent(s) together.

---

## Work Record (GitHub issues and PRs)

Applies to every skill refactor and every other issue-tracked change, in every session, auto mode included. **The issue is the detailed record; the commit message is a short summary that points at it.** **Each thing is written once:** the detail goes in the issue comment for its step, and everything else (PR body, CHANGELOG, build checklist, handoff) says it briefly and links there. Do not copy run tables, file lists or reasoning from one into another. Shafi reviews through GitHub, not the IDE, so what is not written there did not happen. Post each comment before the step it describes is closed (before `exec_complete.py`, which merges the PR with no review gate). Use `gh issue comment <n> --body-file …`; edit bodies only with `gh api … -X PATCH`, never `gh issue edit`.

| Moment | Comment on the sub-issue (or parent, for wave-level work) |
|---|---|
| Issue created | Body states scope, out of scope, owning agent, `sources:` (and banned sources), decisions that apply, and "done when". |
| Discovery or synthesis finished | What was read, what was found, what changed in the plan, and any decision awaiting the product owner. |
| Rebuild finished | File inventory (new, moved, deleted-after-reading), validator, `lint-skill-layout` and `validate-skill-structure` results, owning-agent changes. |
| Evals authored | Who wrote them (a separate subagent), the sources given, the case list, the `Freeze evals:` commit hash. |
| **Each** eval run | The runner posts the run itself (#1508): `**Eval run N: started**` when it begins, rewritten when it ends into the verdict line, per-case table, mean delta, cost, times, who ran it and the freeze status. Check that it appeared; write it by hand only if the runner warned that it could not post. Then add a separate comment: what failed and why; what was changed in the skill in response; "graders unchanged" or the logged grader change and the evidence that the grader was wrong. A run that hit a usage limit is marked `**Eval run N: INVALID**` in that follow-up. A subagent that runs evals passes `--run-by subagent`. |
| Interim decision approved | The decision, who approved it, the date, and what it changes. |
| Before `exec_complete.py` | A real PR body (the script's boilerplate line is not enough): a short summary of what changed, a link to the eval history on the issue, decisions applied, and an **Eval changes after freeze** section, "none" included. |

**The bold first line of each comment is read by a tool.** The Work Timeline page (`shafibabar/work-timeline`, a separate repository) labels issue comments by their lead-in: `**Eval run N: PASS|FAIL|INVALID|started`, `**Decision (`, `**Rebuild finished`, `**Evals authored`, `**Run N diagnosis`, `**Fix applied`. Keep these exact. `**Claude prompt**` and `**Interruption**` comments are posted automatically by a user-level hook on `issue-<number>-…` branches; leave them in place.

Also, per change: a dated `CHANGELOG.md` entry under `[Unreleased]` referencing the PR, and the README progress table (`discovery/fresh-eyes/README.md`) kept current. These and any state record the change makes out of date (build checklist, `HANDOFF.md`, `sdlc-context.json`) go **in the same pull request as the change**, using the draft PR's number and the status they will have once merged. No separate records pull request. The build checklist holds one entry per parent issue (status and pointers), not one per sub-issue.

**Commit messages** are a one-line summary (what changed and the issue number), plus at most a short paragraph. Do not restate eval results, file lists or reasoning in them; link the issue comment instead.

---

## Running Tests

Skills and agents are prose with no build step. Commands, hooks, and scripts are real mechanics, and `tests/` (mirroring `skills/agents/commands/hooks/scripts/schemas`) verifies them by live invocation, not by reading them for coherence.

```
tests/run-smoke-tests.sh                  # everything -- PAID: starts `claude` many times
tests/run-smoke-tests.sh scripts          # one category
tests/run-smoke-tests.sh scripts schemas  # several categories
tests/run-smoke-tests.sh --skill <name>   # contract test for one skill + any agent that uses it
tests/run-smoke-tests.sh --agent <name>   # acceptance test for one agent
tests/run-smoke-tests.sh --changed [ref]  # tests for every file changed since ref (default: HEAD)
```

`--changed` is the quickest way to check a change before opening a PR. It maps every changed file (any file of a skill or its evals, agents, commands, hooks, repo scripts and the scripts that use them, schemas, tests, untracked files included) to its tests, **fails when nothing is selected**, lists changed files that no test covers, says how many selected tests make paid calls, and names (but never runs) the eval commands. After committing, give it the branch you started from. `--list` shows the selection without running it. All three selectors combine; the union runs once, deduped.

Categories: `skills agents commands hooks scripts schemas arch`. The first four make paid model calls; `scripts schemas arch` are free. Each test file is also runnable standalone and prints its own `PASS:`/`FAIL:` lines, e.g.:

```
bash tests/scripts/tdd-gate.test.sh
python3 tests/schemas/sdlc-config.test.py
```

`skills`, `agents`, `commands`, and `hooks` tests load this repo live via `claude --plugin-dir $REPO_ROOT -p ...` (see `tests/lib/harness.sh`) — they need the `claude` CLI on `PATH`, make real model calls, and default to a 90s per-invocation timeout (override with `SMOKE_TEST_TIMEOUT`). `scripts` tests pipe synthetic JSON directly at a `scripts/*.sh` file's stdin — no LLM call. `schemas` tests need `python3` with `jsonschema` installed and validate both known-good and deliberately-invalid instances against the Draft 2020-12 schemas.

**Skill evals (Fresh-Eyes, supersede contract tests).** Every skill refactored under the folder spec gets an eval suite at the repo root, `evals/<skill>/<case>/{prompt.md, graders/*.md}`, run by Claude Code's built-in `claude plugin eval` via `tests/run-skill-evals.sh <skill>`. A case asks something only the skill's content answers well. The verdict passes only if **every case passes and the mean delta against the no-plugin baseline is positive** — a skill Claude answers just as well without adds nothing. Evals live outside `skills/` because the runner refuses an eval dir inside a loaded component directory, and golden answers beside a skill would leak into the run that grades it. The older `tests/skills/<name>.contract.sh` (one `smoke_test_skill` substring probe) stays for every not-yet-refactored skill and is deleted when that skill's evals pass. Cost reference: 3 cases × 3 runs × 2 arms ≈ $4.50–7 / 20 min (uat-plan: $4.49); budget up to $7 per run (the runner's default cap); re-running after a skill fix is fine. **Separate authorship (from #1346 on):** a fresh subagent that never sees the rewritten skill writes the suite (`skills/skill-authoring-standards/templates/eval-author-brief.md`), committed as `Freeze evals: <skill>` before the first run; after that, a grader changes only when shown wrong, never because the skill fails it, and every change is logged in the PR under *Eval changes after freeze*. The runner prints the freeze status and lists changed eval files (`--freeze-status <skill>` checks without a run). On an `issue-<number>-…` branch it also posts the run to that issue (`scripts/record-eval-run.py`; `EVAL_RECORD_OFF=1` switches this off, and a failure to post is a warning that leaves the verdict and exit code alone).

### Governance gate (Architecture Review campaign, P1)

The repo now has a **machine-readable governance layer** — the keystone of the Architecture Review campaign (`ARCHITECTURE-REVIEW-CAMPAIGN.md`). It is data + validators, not a runtime tier:

- **Manifest = component frontmatter** is the single source of truth. `schemas/{skill,agent,command,hook}.schema.json` (Draft 2020-12) validate each component's frontmatter shape; `schemas/workflow.schema.json` is the forward contract P7's declarative workflow specs author to. `scripts/arch/manifest.py` is the shared frontmatter parser (normalizes YAML dates, derives filesystem facts) that all tooling imports.
- **The linters** (`scripts/lint-*.py`): `lint-manifests` (schema-validates every component, and that every skill `sources:` entry exists — **blocking**), `lint-relationships` (**blocking**: broken `related:`/`skills:` refs and mandatory cross-cutting skills; commands, agents and hooks pointing at agents, skills, commands or plugin files that do not exist; hook scripts that are not executable; hook matchers that name no real tool; an agent `name:` differing from its file; the phase gate's agent table; and the naming rule for skill folders and agent, command and shell-script file names, which the naming hook does not check in this repository. Orphan skills are a non-gating warning), `lint-duplication` (recurring blocks + CLAUDE.md restatements → `generated/duplication-report.md` — **report-only**; reads prose from `references/`, `resources/`, `examples/` and `steps/`), `lint-skill-layout` (the folder spec, rules L1–L5 — **blocking** since #1569 left every skill clean), and `lint-portability` (shell constructs that are Linux-only, rules P1–P12 — **blocking** since #1510 left the tree at 0 findings; a guarded use carries a `portable-ok: <reason>` comment). `scripts/validate-skill-structure.sh --all` (frontmatter order, body at most 200 lines, every pointed-to file exists) is **blocking** too.
- **What `lint-duplication` does and does not flag (Arch Review P4).** P4 audited its output and found the original backlog was ~99% false positives, so P4 fixed the *detector* rather than the skills. Its contract now: it **excludes the mandated artifact-frontmatter template** (`name`/`version`/`phase`/`owner`/`created` inside an `## Output Format` block) from corpus assembly — § Artifact Standards *requires* that block, so its recurrence across 62 skills is compliance, not duplication; it **suppresses any finding that already cites its CLAUDE.md home**, because pointing at the canonical home is the behaviour the campaign wants; it matches the **literal** component-naming regex rather than any regex-shaped string; it requires an **enforcement marker co-located** with the methodology names before flagging a methodologies restatement (independent whole-file matching produced hits 37+ lines apart); and for § Ubiquitous Language it detects glossary **reproduction** (the term→definition shape, above a calibrated quorum) rather than term **usage**, which § Ubiquitous Language *mandates*. Its current output is in `generated/duplication-report.md` (on 2026-12-04: 4 recurring-block clusters, which have not been reviewed, and 1 restatement). That restatement (`opentofu-module`) is an **accepted, explained finding, not open work**: the naming regex there governs a service name in a *generated product*, so attributing it to plugin-internal governance would be wrong. See `sdlc-context.json` → `architecture_review_campaign.p4_complete` before re-opening it.
- **The derived catalog (Arch Review P3).** `scripts/arch/build-catalog.py` derives `generated/catalog.json` wholly from component frontmatter (importing `manifest.py`, never re-parsing). It emits components, edges (`agent→skill`, `skill→related`, `skill→produces`, `skill→research` from `sources:`), the **artifact reverse index** (`artifact → producing skills` — the seed of the artifact-dependency graph P7 extends), the **capability view** (the derived view over `domain:`; capability is never a hand-authored tier), and coverage/counts — including `skills_with_<folder>` for every spec folder, `skills_with_evals`, and research grounding (`skills_with_sources`, `research_files_cited`). The catalog is **committed** and must be **deterministic** — sorted throughout, no timestamp, no generator-version field — so it changes if and only if a component changed. Rebuild with `python3 scripts/arch/build-catalog.py` whenever you touch component frontmatter.
- **The gate:** `scripts/lint-all.sh` runs eight steps — the schema+arch tests (which include: every skill has a contract test or an eval suite, `memory-recall` being the one listed exception), `lint-manifests`, `lint-duplication`, `lint-relationships`, the catalog staleness check, `lint-skill-layout`, `lint-portability` and `validate-skill-structure.sh --all`. Only `lint-duplication` is report-only; the gate exits non-zero only on a blocking failure. It is wired into `tests/run-smoke-tests.sh` (the `arch` category) and `.github/workflows/governance.yml`, which runs on PRs and on pushes to `main`: the gate always runs on Linux; the `scripts schemas arch` tests are skipped when only records changed; the macOS job (system tools and Bash 3.2) runs when scripts, tests, hooks or workflows changed (`scripts/classify-changes.sh`). The `arch` category additionally runs `tests/arch/*.test.sh` (the gate's own contract test) — those are deliberately *not* globbed by `lint-all.sh` itself, since the gate running its own test would recurse without end.

Cycle/DAG validation is **not** run over `related:` (a bidirectional see-also); it belongs to the artifact-dependency graph that P2 (`produces:`) and P7 (workflow `depends_on`) build.

Under non-interactive `-p` invocation, slash commands only resolve in their namespaced form (`/<plugin-name>:<command>`, e.g. `/sdlc-artifact-factory:sdlc-status`) — the bare form (`/sdlc-status`) that works interactively returns "Unknown command" under `-p`. `smoke_test_command_contains` in the harness auto-namespaces, so individual command test files can keep using the bare form.

---

## Non-Negotiable Methodology

These five methodologies are mandatory. Their absence in any artifact where they apply is a **defect** — not a warning, not advisory. They apply at every product scale profile: `lean` produces fewer and shorter artifacts (see `skills/artifact-manifest/resources/phase-requirements.json`), never a skipped methodology.

| Methodology | Where It Applies |
|---|---|
| **Domain-Driven Design** | Design, Implement — every service, every bounded context |
| **Event Storming** | Design — every domain and subdomain before any architecture decisions |
| **Test-Driven Development** | Implement — tests are written before implementation code, always |
| **Behavior-Driven Development** | Implement, Quality — Gherkin feature files for all acceptance criteria |
| **SOLID** | Implement — every class, function, and module in generated code |

---

## Component Architecture

One rule governs which component type to create:

```
Skills     = Expertise    — knowledge, standards, patterns. No reasoning, no decisions.
Agents     = Reasoning    — design, analysis, code generation, test writing. Use skills for knowledge.
Commands   = Workflows    — user-facing phase drivers. Orchestrate agents. No domain expertise.
Hooks      = Governance   — event-driven, self-imposed <2s target, idempotent. Validate only. No business logic.
Scripts    = Actions      — atomic, deterministic, stateless. Single purpose. Invoked by hooks/commands (repo-root `scripts/`) or by the agent applying a skill that owns one (`skills/<name>/scripts/`) — not a discovered component type either way.
MCP        = Integrations — external systems. Deferred.
LSP        = Code intel   — language-aware analysis. Pending.
Memory     = Retrieval    — self-contained context/search engine (scripts/memory/). See "Memory Engine" below.
```

**Component hierarchy:**
```
Command → Agent → Skill
Agent → Script (via Bash)
Hook → Script (command-type handlers) or → Agent/Skill (prompt/agent-type handlers)
```

**The anti-patterns that must never appear:**
- Skill that reasons or decides → move reasoning to an Agent
- Agent that stores large domain knowledge → move knowledge to a Skill
- Command that contains methodology → belongs in a Skill
- Hook that runs a workflow → hooks validate only
- Script that makes business decisions → decisions belong in Agents

**Two boundary clarifications:**
- Decision *criteria* — selection tables, "use when / do not use when" guides, defaults — are knowledge and belong in Skills. *Applying* those criteria to a specific system is reasoning and belongs in Agents. A pattern-selection table in a skill is not a violation.
- An agent may carry a compressed **Behavioral Directives** index: short imperative bullets that each cite the owning skill in parentheses. This is a table of contents into skills, not stored knowledge. Any directive whose substance is not actually present in the cited skill is a defect — move the substance into the skill.

---

## Skill Authoring & Progressive Disclosure

Every skill's *shape*, not just its content, follows a stated rubric: `skills/skill-authoring-standards/SKILL.md` (v2, Fresh-Eyes). In brief — one mandatory entry file and seven optional folders, each created **only when content earns it** (an empty folder is a defect):

| Part | Holds | Loaded when |
|---|---|---|
| `SKILL.md` (mandatory, uppercase) | Decision-shaping guidance + pointers saying *when* to open each folder file | Every time the skill's trigger surface matches |
| `references/` | Documentation and standards to look up | The body says to consult it for a specific question |
| `resources/` | Rule sets, dictionaries, rigid schemas the output is cross-checked against | Before handing off, to validate output |
| `templates/` | Skeletons copied and filled (artifact documents, scaffolds) | When producing the artifact |
| `examples/` | Input → output demonstrations, simplest real case → hardest (multi-tenant, HA, multi-tier, scale) | For edge cases, ambiguity, the harder variants |
| `steps/` | One file per stage of a long multi-stage procedure | One stage at a time |
| `scripts/` | Deterministic executables (exact calculation, validation, scaffolding) — each tested in `tests/scripts/` | When the procedure says to run one |
| `assets/` | Media, binary files, env/property files, metadata schemas | When the procedure needs the file itself |

**Pointers** into a skill's own folders are relative and start with `./` (`./templates/plan.md`, `../examples/x.md` from inside a folder) — the `./` keeps them unambiguous against product paths (a Helm chart's `templates/`) and the repo-root `scripts/`. Never `skills/<name>/…`, an absolute path, or the plugin-root variable pointing into `skills/` (it remains correct for the plugin's own repo-root scripts). Every folder file is self-contained and reachable from `SKILL.md`. `scripts/lint-skill-layout.py` checks all of this; `scripts/validate-skill-structure.sh` runs it per skill alongside the frontmatter and 200-line body checks.

**Grounding:** where a `research/` book informs a skill, the prose names it and the optional `sources:` frontmatter field lists it (`research/<cluster>/<file>.md`); the gate fails on a listed file that does not exist. **Evals** live at the repo root (`evals/<skill>/`) — see § Running Tests. A skill-owned `scripts/` file is invoked by the agent applying that skill — a different invocation context from the repo-root `scripts/` folder in "Command and Hook Mechanics" below, under the same Scripts = Actions rule.

`description` is the literal discovery/matching surface a skill fires on, not a summary written for a human reader. Version bumps follow a two-surface rule: a `description` change that could alter what prompts match it is MAJOR; body or folder content added without changing the trigger surface is MINOR; wording-only fixes are PATCH. An optional `related:` field declares which other skills a skill's prose references.

Full rubric, worked reasoning, Quality Criteria, and Anti-Patterns: `skill-authoring-standards`.

---

## Naming Conventions

All component names must match: `^[a-z0-9]+(-[a-z0-9]+)*$`

| Component | Convention | Examples |
|---|---|---|
| Skills | `<domain-noun>` or `<action-noun>` | `vision-statement`, `go-chi-handler`, `bdd-feature-file` |
| Agents | `<role-noun>` | `backend-engineer`, `domain-modeler` |
| Commands | `/sdlc-<verb-or-noun>` | `/sdlc-start`, `/sdlc-implement`, `/sdlc-adr` |
| Hooks | `<validate/check/enforce/tdd>-<noun>` | `pre-phase-advance`, `tdd-gate` |
| Scripts | `<action>-<noun>.sh` | `validate-artifact-structure.sh`, `generate-artifact-id.sh` |

---

## Ubiquitous Language

These terms must be used consistently across every artifact. Never substitute synonyms.

**Core DDD terms:**
`Bounded Context` · `Ubiquitous Language` · `Domain Event` · `Aggregate` · `Command` · `Read Model` · `Write Model` · `Subdomain` · `Context Map` · `Anti-Corruption Layer`

**Event-driven terms:**
`Transactional Outbox` · `Dead Letter Queue` · `Idempotency` · `Event Choreography` · `Eventual Consistency` · `Change Data Capture` · `Circuit Breaker` · `Retry and Backoff` · `Saga` · `Compensating Transaction` · `Semantic Lock`

**Testing terms:**
`Test Pyramid` · `Consumer-Driven Contract` · `Specification by Example` · `Feature File` · `Scenario` · `Given/When/Then` · `Test Fixture` · `Mutation Testing`

**Platform terms:**
`GitOps` · `Infrastructure as Code` · `Helm Chart` · `OpenTofu Module` · `Service Mesh` · `Blue-Green Deployment` · `Canary Deployment` · `Pipeline of Pipelines`

**Security terms:**
`Zero Trust Architecture` · `Principle of Least Privilege` · `Attribute-Based Access Control` · `Non-Repudiation` · `Encryption at Rest` · `Encryption in Transit` · `Secrets Management`

Full glossary: `skills/glossary-management/` (built in Chunk 4).

---

## Tech Stack Defaults

These defaults apply to all generated code and configuration unless overridden in `sdlc-config.json` at `/sdlc-start`.

The copy the installed plugin actually reads is `skills/sdlc-config-management/resources/tech-stack-defaults.json` (this file is not shipped to users); `tests/arch/plugin-paths.test.py` fails the gate if the two tables differ. Change both together.

| Concern | Default |
|---|---|
| Backend language | Go |
| API framework | `net/http` + `chi` |
| Frontend | React + TypeScript |
| Primary database | PostgreSQL + `pgx` |
| Message broker | Redpanda |
| Graph database | Apache AGE (PostgreSQL extension) |
| CI/CD | GitHub Actions |
| IaC | OpenTofu + Helm |
| Service mesh | Linkerd (automatic mTLS) |
| Container orchestration | Kubernetes |
| Observability | OpenTelemetry + Prometheus + Tempo + Grafana |

---

## Artifact Standards

Every artifact produced by this plugin must:

1. Have a frontmatter block with `name`, `version`, `phase`, `owner`, `created`, and `summary` fields. `summary` is one sentence (≤ ~200 chars) stating what the artifact establishes — the memory engine indexes it verbatim as the artifact's abstract (L0), so it must be specific enough to find the artifact by search. Enforced at write time by `validate-artifact-structure`.
2. Use only terms from the canonical glossary (`skills/glossary-management/`).
3. Be traceable — reference the requirement, event, or decision that caused it to exist.
4. Apply all non-negotiable methodologies applicable to its type.
5. Be reviewable by Shafi without IDE tooling — plain Markdown, clear structure.

This applies to artifacts the plugin *emits* (vision statements, ADRs, feature files, …) and to every `## Output Format` template inside a skill — templates use the key `name:`, never `artifact:`.

### Component Frontmatter

The plugin's own components carry these canonical schemas — no other shapes are permitted:

| Component | File location | Required frontmatter fields, in order |
|---|---|---|
| Skill | `skills/<name>/SKILL.md` (flat, verified discoverable) | `name, description, version, phase, owner, created, tags` |
| Agent | `agents/<name>.md` (flat, verified discoverable) | `name, description, role, version, phase, owner, created, inputs, outputs, skills, tools, tags` |

Every agent's `skills:` list includes `glossary-management`, `methodology-review` and `memory-recall` in addition to its domain skills — `skills:` preloads each skill's full content, and it is the only way the memory rule reaches an installed user's agents (they never receive this file). Every agent declares the same `tools: [Read, Write, Edit, Glob, Grep, Bash, Skill]` (`Skill` because an agent-type hook fired by an agent's write runs with that agent's tools, and the methodology-review hook loads its criteria through it — #1290): Claude Code's `tools:` is an **allow-list**, not a list of extras (`tools: [Bash]` gave Bash alone; `tools: []` gave nothing), and the agent schema enforces the exact set. Agents create files with Write and change them with Edit, never through the shell, so the Write hooks see every file (each agent's `## Tools` section; #1254).

A skill may additionally declare two optional fields, not part of the required, ordered schema above and not required on every skill: `related:` (other skill names its prose references) and `sources:` (the `research/<cluster>/<file>.md` files its content draws on — every entry must exist; `lint-manifests` blocks otherwise). See `skill-authoring-standards`.

**Manifest fields (Arch Review P2 — complete).** Every skill additionally authors three manifest fields, placed immediately after `tags:`:

| Field | Holds | Rule |
|---|---|---|
| `produces` | The artifact applying the skill yields — an artifact noun, not the skill's own name unless the two genuinely coincide (`adr-authoring` → `architecture-decision-record`). A list when a skill truly yields more than one (`slo-definition`). | Authored, never derived |
| `domain` | The logical `skill_domains` grouping — a tag, never a filesystem path. One of: `architecture · backend · data · discovery · domain-modeling · frontend · governance · observability · platform · security · strategy · testing · ux · validation`. Follows the owning agent, except where subject matter overrides (test skills are `testing`, instrumentation skills are `observability`, regardless of owner). | Authored, never derived |
| `status` | Maturity: `experimental` \| `stable` \| `complete`. | Authored, never derived |

Every skill carries all three. `status` means how far a skill may be relied on: `experimental` (being written or rewritten; no agent should preload it), `stable` (passes the structure and layout checks and is in use — the normal value), `complete` (stable, and no further work planned). Whether it has been rebuilt and evaluated is derived from `evals/<skill>/`, not recorded in `status`. These are the non-derivable, *consumed* inputs to the derived catalog (P3) and the artifact-dependency graph; everything derivable from the filesystem stays derived. Because every skill now declares a `domain`, the orphan-skill count is 0 and `lint-relationships` is **blocking** in the governance gate.

**Agents carry the same three manifest fields (Arch Review P5, finished for 9 of 13 agents by the Fresh-Eyes agent pass).** An agent file authors `produces` / `domain` / `status` after `tags:`, exactly as a skill does, so the catalog can answer *artifact → producing **agent*** alongside *artifact → producing skill*. `produces` lists the artifact names the agent yields, in the same order as its prose `outputs:` list (so the two diff line-for-line), drawn only from the artifact vocabulary already in `generated/catalog.json` — never invented. The candidate set is the union of the agent's `skills:`' own `produces`; the agent's `Owns` line is the authority over which of those it actually claims. The three cross-cutting artifacts (`ubiquitous-language-glossary`, `methodology-compliance-report`, `handoff-record`) are excluded — nearly every agent applies those skills, so claiming their artifacts would make "who produces this?" meaningless. Stack-neutral artifacts (`dockerfile`, `makefile`, `schema-migration`, …) are claimed **per instance**, not exclusively: `backend-engineer` claims the Go image and `frontend-engineer` the React one; only a *same-stack* duplicate claim is an overlap defect. `capability` is never authored — it is derived from `domain`.

**9 of the 13 agents carry these fields today.** Five came from P5 children: `backend-engineer`, `data-architect`, `frontend-engineer`, `platform-engineer` and `product-strategist`. A sixth P5 child wired the fields through `manifest.py` → `lint-manifests.py` → `build-catalog.py`, which is what makes `additionalProperties: false` genuinely enforced on agents. Four more came from the Fresh-Eyes agent pass (#1539, D049): `domain-modeler`, `enterprise-architect`, `requirements-analyst` and `test-strategist`. The remaining 4 (`data-engineer`, `security-architect`, `security-engineer`, `ux-architect`) are the work of #1570; an agent without them is not yet a violation, and `schemas/agent.schema.json` leaves the three fields shape-unconstrained, and P8, which would have tightened it, is dropped (D050). Record: `sdlc-context.json` → `architecture_review_campaign.p5_progress`.

### Command and Hook Mechanics

Commands and hooks are real Claude Code mechanics, not documentation. Their shape is fixed by the platform, not by this plugin's conventions:

- **Commands** are single files at `commands/<name>.md`. Frontmatter is `description` (required), `argument-hint`, `allowed-tools`, `model`, `disable-model-invocation` — never the Skill/Agent schema above. The body is a prompt: it instructs Claude to read the product's state (`scripts/product-state.py status`), gather the artifacts a downstream agent needs, and invoke that agent via the Agent tool. `$ARGUMENTS` (everything after the command name) or `$0`/`$1`... (positional, split on `argument-hint`) substitute user input into the prompt. A command cannot programmatically invoke an agent — it can only instruct Claude to do so; the instruction must be concrete enough that Claude reliably does it.
- **Hooks act only in a project that holds a product** (`<project root>/artifacts/*/_manifest.json`) and are silent everywhere else, this repository included (memory features also run where `.sdlc-memory/` already exists). Every hook, the phase gate and `product-state.py` take the project root and read their event (from standard input, never an argument) through `scripts/sdlc_project.py`; hook commands quote `"${CLAUDE_PLUGIN_ROOT}"` (#1568).
- **Hooks** are entries in the single file `hooks/hooks.json`, matching the same schema as the `hooks` key in `settings.json`. Real events: `PreToolUse`, `PostToolUse`, `UserPromptSubmit`, `Stop`, `SubagentStop`, `SessionStart`, `SessionEnd`, `PreCompact`, `Notification`, `PermissionRequest`, `PermissionDenied`. A hook entry has a `matcher` (tool name or regex) and one or more handlers of type `command` (a script under `scripts/`, JSON on stdin, exit 0/2/other = success/block/non-blocking-error), `prompt` (single-turn LLM judgment — the right choice for a hook that consults `methodology-review`'s or `glossary-management`'s criteria), or `agent` (a full subagent with tool access). There is no `HOOK.md` file, no per-hook frontmatter, and no `before-file-create`/`after-agent`-style events — those never existed in Claude Code.
- **Scripts** (`scripts/*.sh` at the repo root) are plain shell scripts with no discovery mechanism and no frontmatter. Every script and test in this repository runs the same on Linux and on stock macOS (Bash 3.2, BSD `sed`/`awk`/`grep`, no Homebrew tools): `skills/skill-authoring-standards/references/portable-scripts.md` lists what breaks and what to write instead, and `scripts/lint-portability.py` checks it (#1510). A hook's `command` handler or a command's prompt body (via the Bash tool) is the only way a repo-root script runs. A skill may additionally own `skills/<name>/scripts/*.sh` — same rule, but invoked by the agent applying that skill rather than by a hook or command; see "Skill Authoring & Progressive Disclosure" above and `skill-authoring-standards`. "Tools" in real Claude Code vocabulary means MCP-server-exposed tools specifically — never use that word for these scripts.

---

## Agent Behaviour Rules

Every agent in this plugin must:

- **Produce real outputs** — not design notes. `backend-engineer` produces runnable Go code. `test-strategist` produces executable test files. `frontend-engineer` produces runnable React+TypeScript code.
- **Own its domain completely** — produce all design artifacts, implementation artifacts, and documentation for its domain. Do not narrow scope to code-only or design-only.
- **Declare what it owns and does not own** in its agent file (`agents/<name>.md`).
- **Never overlap** with another agent's domain.
- **Always check** the product's state (`scripts/product-state.py status`: current phase and what artifacts already exist) before producing new ones.

---

## Phase Gate Rules

A phase does not advance until the user has approved it. A product's state lives in one file, `artifacts/<product>/_manifest.json`:
- The `post-artifact-created` hook registers every artifact written or edited. Changing an artifact the user already approved sends it back to draft (`reopened_on`); its phase stays approved, but no later phase can be completed until the user re-approves it (#1288).
- `scripts/product-state.py` records what the user decides: `approve <path>` after the user approves an artifact, and `complete <phase>` once every artifact the phase requires is approved. What "required" means, and each artifact's canonical path, is `skills/artifact-manifest/resources/phase-requirements.json`. Only the user's explicit say-so overrides a refusal, and the reason is stored.
- The `pre-phase-advance` hook lets an agent start only when its preceding phase is approved in the manifest.

Every artifact is also checked as it is written **or edited** (#1288): `validate-artifact-structure` (frontmatter, on the post-edit text for an Edit), terminology drift by `terminology-drift-detector` (warning-only), and methodology review by a `type: "agent"` hook that loads `methodology-review` through the Skill tool (hook subagents can't Read plugin files from a product repo, and hook prompts don't expand `${CLAUDE_PLUGIN_ROOT}`), runs only for writes under `artifacts/`, and fails closed if it can't load its criteria (#1255).

All of these run only in a project that holds a product (#1568). Without `python3` they cannot run; `preflight-tools` says so at session start.

The `tdd-gate` hook checks:
- Before a Go, TypeScript or Python implementation file is written or edited, a matching test file must already exist and hold at least one test function or case. That is all it checks: it compares no dates or commits and does not judge what the test tests. Narrow exemptions (test-support folders, configuration, type declarations, thin entry and index files, `conftest.py`, `__init__.py`, migrations) are listed in `scripts/tdd-gate.sh`.

---

## Context File Maintenance

`sdlc-context.json` holds this plugin's relatively static sections (`_meta`, `project`, `working_agreements`, `methodology`, `tech_stack`, `first_product`, `plugin_architecture`, `agents`, `skill_domains`, `commands`, `hooks`, `scripts`) and three campaign blocks (`fresh_eyes_discovery`, `fresh_eyes_campaign`, `architecture_review_campaign`); where the work is now belongs in `discovery/fresh-eyes/HANDOFF.md`, not here. Its former fast-growing log sections (`build_checklist`, `decisions`, `open_questions`, `anti_patterns`) were migrated into the SDLC memory engine (see "Memory Engine" below) and now live as individually retrievable nodes under `sdlc://self/...` in `.sdlc-memory/`. Do not append to those arrays in `sdlc-context.json` again — they no longer exist there. Record a new decision, resolve a question, or close a checklist chunk by writing/editing the corresponding file under `.sdlc-memory/tree/self/...` and running `ingest.py`, per `skills/memory-recall`.

---

## Memory Engine

`scripts/memory/` is this plugin's self-contained, OpenViking-parity context/retrieval engine — a repo that holds a product gets its own `.sdlc-memory/`, created on first use. No other repo gets one; where the folder already exists (this plugin's own repo does), memory keeps working. It reimplements OpenViking's architecture locally, with no MCP server and no dependency on the OpenViking repo/service:

- A hierarchical L0 (abstract) / L1 (overview) / L2 (detail) context tree over every product artifact, research file, skill, and this plugin's own project memory (`sdlc://product/...`, `sdlc://research/...`, `sdlc://skills/...`, `sdlc://self/...`).
- Hybrid dense (local `fastembed` embeddings) + sparse (SQLite FTS5/BM25) search, best-first tree-walk retrieval with score propagation and convergence, and a local cross-encoder reranker — `scripts/memory/retrieve.py`, ported from OpenViking's `hierarchical_retriever.py`.
- Hotness lifecycle scoring (`scripts/memory/hotness.py`, same `sigmoid(log1p(active_count)) * exp(-decay*age)` formula) so frequently- and recently-accessed context ranks higher.
- Real dependencies (`fastembed`, `sqlite-vec`, about 220 MB) are **installed only on request** (D050): the user runs `/sdlc-memory-install`, which runs `scripts/memory/bootstrap.sh` to install into an isolated `.sdlc-memory/.venv`. No hook installs anything. A failed or interrupted install is recorded in `.sdlc-memory/.bootstrap-failed` and its half-made folder removed; downloaded models are cached in the user's cache folder; a `.sdlc-memory/.skip-install` file makes the installer refuse. Without the libraries the same code uses dependency-free BM25/lexical matching. `.sdlc-memory/` is created only when something is first indexed in a product, together with its `.gitignore` entries; session orientation and prompt recall never create it.
- `SessionStart` and `UserPromptSubmit` hooks (`scripts/memory-session-orient.sh`, `scripts/memory-prompt-recall.sh`) surface cheap, always-on abstract-level orientation automatically every session/turn. Deeper `--mode thinking` drill-down is agent-invoked (`skills/memory-recall`), matching how an OpenViking-integrated agent calls its own search tool rather than paying for a full tree walk on every turn.
- Indexing is automatic on write where the plugin's hooks run: `post-artifact-created.sh` registers a product artifact first, then runs `scripts/memory/ingest.py` in the background. When editing this repository's own memory files, run `bash scripts/memory/run.sh scripts/memory/ingest.py <file>` yourself.

See `skills/memory-recall` for the rule every agent follows (search first, read full content only for what retrieval surfaces) and `scripts/memory/*.py`'s own docstrings for the ported algorithm details.

---

## Budget and Frugality

- Open-source over paid tooling at every decision point.
- No external paid APIs added without explicit approval.
- Prefer simpler solutions over sophisticated ones when outcomes are equivalent.
- Every added dependency must justify its presence against the frugality constraint.
