# SDLC Artifact Factory

> A Claude Code plugin that drives any product through its full software development lifecycle — from strategy to customer validation — producing real, reviewable, standards-compliant artifacts at every phase.

**Author:** Shafi Babar | **Version:** 0.1.0 | **Status:** Active Development

> **Active work (2026-10-11 →):** the **Fresh-Eyes Refactor** — every skill augmented with the `research/` library where it applies and restructured to a seven-folder progressive-disclosure spec (`references/ resources/ templates/ examples/ steps/ scripts/ assets/`), with research grounding declared in a `sources:` field and behaviour proven by per-skill evals that must beat the no-plugin baseline. Phase A (the standard and its tooling) is parent issue #1224; resume from `discovery/fresh-eyes/README.md`. The Architecture Review campaign below is **paused at P5 (5/15)**, not abandoned.
>
> **Paused:** the **Architecture Review campaign** — making the platform's component relationships and standards machine-explicit and self-enforcing (manifests as enriched frontmatter, a derived catalog, declarative workflow specs, and a consistency linter). The governance foundation (P1) is merged — component-frontmatter schemas + a consistency linter gate (`scripts/lint-all.sh`, CI-enforced) — skill manifest enrichment (P2) is complete (all 186 skills declare `produces`/`domain`/`status`, driving broken cross-references and orphan skills to 0), the derived component catalog (P3) is live — [`generated/catalog.json`](generated/catalog.json) is derived from component frontmatter, committed for review, and gated on staleness so it can never drift from the tree — and skill de-duplication (P4) is complete, though **not** as chartered: auditing the duplication backlog before acting on it showed ~99% of it was false positives (the *mandated* artifact-frontmatter template recurring across 62 skills is compliance, not duplication), so P4 sharpened the detector instead of deleting compliant skill prose, taking [`generated/duplication-report.md`](generated/duplication-report.md) from 13 recurring-block clusters + 7 restatements to **0 + 1** — that last one an accepted, explained finding rather than open work. **The agent deep refactor (P5) is under way and is *not* finished: 5 of 15 children are done** (`product-strategist`, `backend-engineer`, `frontend-engineer`, `platform-engineer`, plus the child that wired agent manifest fields through the linter and catalog), taking agent→artifact edges from 0 to 67 and closing a real hole where a typo'd agent field passed the governance gate silently. That work was merged to `main` early, at 5/15 rather than at parent completion, so five finished and verified refactors would not sit on a branch indefinitely — a deliberate one-off deviation from the campaign's own merge rule. **9 agents still have no P5 child**, so a merged P5 branch does not mean a completed P5. See [`ARCHITECTURE-REVIEW-CAMPAIGN.md`](ARCHITECTURE-REVIEW-CAMPAIGN.md) for the plan and resumable status.

---

## Table of Contents

- [Executive Summary](#executive-summary)
- [Repository Metadata](#repository-metadata)
- [Why This Repository Exists](#why-this-repository-exists)
- [Repository Vision](#repository-vision)
- [Core Objectives](#core-objectives)
- [Repository Structure](#repository-structure)
- [SDLC Artifact Framework](#sdlc-artifact-framework)
- [Artifact Standards](#artifact-standards)
- [Documentation Standards](#documentation-standards)
- [Repository Governance](#repository-governance)
- [AI-Assisted Development Standards](#ai-assisted-development-standards)
  - [Component Architecture](#component-architecture)
  - [Skills](#skills)
  - [Agents](#agents)
  - [Commands](#commands)
  - [Hooks](#hooks)
  - [MCP Servers](#mcp-servers)
  - [LSP Integrations](#lsp-integrations)
  - [Scripts](#scripts)
  - [Component Selection Guide](#component-selection-guide)
- [Architectural Principles](#architectural-principles)
- [Contributor Guide](#contributor-guide)
- [Repository Workflows](#repository-workflows)
- [Standards Reference](#standards-reference)
- [Future Repository Evolution](#future-repository-evolution)
- [Frequently Asked Questions](#frequently-asked-questions)
- [Glossary](#glossary)
- [References](#references)

---

## Executive Summary

### Vision

Build a reusable, distributable Claude Code plugin that acts as a complete virtual engineering team — capable of taking any problem statement and producing enterprise-grade, methodology-compliant artifacts across every phase of the software development lifecycle.

### Purpose

The SDLC Artifact Factory eliminates the gap between product intent and engineering execution. It operationalizes industry-proven methodologies (DDD, Event Storming, TDD, BDD, SOLID) as enforced standards rather than suggestions, ensuring every product built through this plugin is built the same disciplined way.

### Problem Statement

Building software products at a professional quality bar requires deep, simultaneous expertise across product management, architecture, engineering, testing, security, data, and platform operations. Most teams lack complete coverage. This plugin bridges that gap through AI-assisted development that is governed, traceable, and methodology-compliant by design.

### Intended Audience

| Audience | How This Repository Serves Them |
|---|---|
| Product Managers | Drives the full lifecycle from vision to UAT |
| Architects | Enforces DDD, CQRS, event-driven, and distributed system patterns |
| Platform Engineers | Provides deployment, CI/CD, and multi-tenancy scaffolding |
| AI Engineers | Defines the agent roster, skills, hooks, and MCP integrations |
| Contributors | Documents standards, conventions, and governance expectations |
| Enterprise Users | Produces auditable, compliance-ready artifact trails |

### Expected Outcomes

- Every product built through this plugin produces the same complete artifact set
- Methodology compliance is enforced, not advisory
- Artifacts are reviewable, versioned, and traceable
- The plugin itself is built using the same standards it enforces

---

## Repository Metadata

| Attribute | Value |
|---|---|
| **Repository Purpose** | Claude Code plugin for full-lifecycle, artifact-producing SDLC automation |
| **Status** | Active Development |
| **Maturity** | Complete and live-verified (186 skills, 13 agents, 16 commands, 7 hooks, 7 schemas) — Fresh-Eyes Refactor active: Waves 1 to 3 merged (Wave 3, testing, 24 skills rebuilt, merged 2026-12-03); agent pass merged (9 of 13 agents at the P5 standard); Architecture Review campaign paused at P5 (9 of 13 agents done) |
| **Documentation Standard** | Markdown, GitHub-compatible, frontmatter-governed |
| **Governance Model** | Methodology-first; DDD, Event Storming, TDD, BDD, and SOLID are non-negotiable |
| **Target Users** | Product Managers, Architects, Engineers, AI Engineers, Enterprise Teams |
| **Primary Deliverables** | Skills, Agents, Commands, Hooks, MCP Servers, LSP Integrations, Scripts |
| **Methodology Enforcement** | Blocking — absence of applicable methodology in an artifact is a defect |
| **Budget Posture** | Frugal — process over tooling, iterative delivery |

---

## Why This Repository Exists

### The Business Problem

Shipping quality software products consistently requires simultaneous expertise that no single person or small team possesses. Product strategy, architecture, UX, backend engineering, testing, security, data, and platform operations must all be performed — and coordinated — correctly.

### The Engineering Problem

Even when expertise exists, consistency fails at scale. Patterns drift. Standards erode. Methodology is applied unevenly. Artifacts from the strategy phase don't connect cleanly to design, which doesn't connect cleanly to implementation. Reviews find gaps only after significant cost has been incurred.

### The Documentation Problem

Documentation is written after the fact, if at all. Artifacts are not traceable to decisions. There is no shared ubiquitous language enforced across teams. Context is held in people's heads, not in reviewable artifacts.

### The AI-Assisted Development Problem

AI coding assistants are powerful but undirected. Without a governing structure — a defined agent roster, skill library, hook system, and methodology backbone — AI assistance produces inconsistent outputs, reinvents patterns per session, and cannot be audited or reproduced.

### The Solution

The SDLC Artifact Factory provides a governing structure for AI-assisted product development. It defines what to build, how to build it, which methodology applies where, and what every artifact must contain. The result is a replicable, auditable, methodology-compliant product development pipeline.

---

## Repository Vision

### Long-Term Vision

A reusable, distributable plugin that any team can install into Claude Code and immediately gain access to a complete virtual engineering capability — from problem statement to deployed, tested, customer-validated product.

### Guiding Principles

- **The plugin builds other products.** Every product built through this plugin must be built the same disciplined way. The plugin itself must also be built that way.
- **Methodology is non-negotiable.** DDD, Event Storming, TDD, BDD, and SOLID are not optional. Their absence in any applicable artifact is a defect.
- **Process over tooling.** Prefer disciplined, frugal, iterative delivery over expensive or complex toolchain choices.
- **Ubiquitous language must not drift.** Terminology defined in the canonical glossary must remain identical across every agent, skill, hook, command, MCP, and LSP.
- **Thin vertical slices over broad coverage.** Earn breadth iteratively. A working end-to-end slice is more valuable than broad, shallow coverage.
- **Every component has one responsibility.** Skills hold knowledge. Agents reason. Commands orchestrate. Hooks automate. Scripts act. MCPs integrate. LSPs understand code.

### Success Criteria

- A problem statement entered into the plugin produces a complete, phase-gated artifact trail
- Every artifact passes its governance hook validation
- No methodology violation (DDD, TDD, BDD, SOLID, Event Storming) is undetected
- The plugin is self-documenting and self-validating
- A new contributor can onboard from this README alone

---

## Core Objectives

### Documentation
- All artifacts follow defined metadata standards
- All artifacts are structured, versioned, and navigable
- Documentation is co-produced with the artifact, not added afterward

### Governance
- Methodology enforcement is automated where possible, blocking where required
- Every component type (Skill, Agent, Command, Hook, Script, MCP, LSP) has a validated schema
- Ubiquitous language is codified and enforced via the canonical glossary

### Automation
- Phase gates are automated through hooks
- Artifact validation runs before save
- Naming convention enforcement is automatic

### Quality
- TDD and BDD are operationalized, not mentioned
- Test coverage is tracked and enforced
- Every test type (unit, integration, contract, e2e, performance, load, security, compliance) is produced

### Reusability
- All agents, skills, and commands are reusable across projects, repositories, and teams
- No product-specific logic unless unavoidable
- Components are composable into larger workflows

### Standardization
- One frontmatter schema per component type
- One directory structure per component type
- One naming convention per component type

---

## What the Plugin Does on Your Machine

- **It acts only in a project that holds a product** (`artifacts/<product>/_manifest.json` at the project root, created by `/sdlc-start`). In every other folder its checks block nothing and write nothing. A repository holds one product.
- **What its checks need:** `bash` and `python3` (3.8 or newer), on macOS, Linux or WSL2. Without `python3` the checks cannot run, and you are told at session start.
- **In a product it writes:** the product's `_manifest.json`, a `.sdlc-memory/` folder, and two `.gitignore` lines.
- **Optional search libraries (about 220 MB):** installed only if you run `/sdlc-memory-install`. To remove them, delete `.sdlc-memory/.venv`, and `~/.cache/sdlc-artifact-factory` for the downloaded models.
- **The test-first check** only requires a test file that holds at least one test. It cannot tell whether the test was written first or tests anything.

---

## Repository Structure

```
sdlc-artifact-factory/
├── .claude-plugin/           # Plugin manifest (plugin.json only)
│   └── plugin.json
├── CLAUDE.md                 # Always-on standards — read every session
├── sdlc-context.json         # Factory memory: project context, tech stack, working agreements (build checklist/decisions/questions live in .sdlc-memory/)
├── settings.json             # Default settings applied when plugin is enabled
├── skills/                   # Skills — flat, one directory per skill (domain is a tag, not a path)
│   └── <skill-name>/
│       ├── SKILL.md          # Mandatory entry file: guidance + pointers saying when to open each folder
│       └── references/ resources/ templates/ examples/ steps/ scripts/ assets/
│                             # Optional — only the folders the content earns (see Progressive Disclosure)
├── evals/                    # Per-skill eval suites: evals/<skill>/<case>/{prompt.md, graders/} (claude plugin eval)
├── agents/                   # Subagent definitions — flat, one file per agent
│   └── <agent-name>.md
├── commands/                 # Real slash commands, one file each
│   └── <name>.md
├── hooks/                    # Real hook bindings, one file for all of them
│   └── hooks.json
├── scripts/                  # Shell scripts backing hooks.json and commands
├── schemas/                  # sdlc-config.schema.json + sdlc-manifest.schema.json — Draft 2020-12, tested
├── mcp/                      # MCP server definitions           (deferred)
├── lsp/                      # LSP integrations                 (deferred)
├── monitors/, output-styles/, themes/, bin/   # placeholders
├── README.md
├── LICENSE
└── CHANGELOG.md
```

Skills carry exactly one definition file per component (`SKILL.md`) and are pure prose, consumed by Claude — no build step, no runtime. Skills, agents, commands, hooks, and scripts are all real, verified, auto-discovered Claude Code mechanics: `skills/<name>/SKILL.md` (flat — skills were originally domain-nested and confirmed undiscoverable in that shape; domain survives only as a `tags`/`phase` frontmatter concept and in `sdlc-context.json`'s `skill_domains`, not as a directory), `agents/<name>.md`, `commands/*.md`, and `hooks/hooks.json` are all found by Claude Code without any manifest wiring — `.claude-plugin/plugin.json`'s `components` map is human documentation only.

### Directory Reference

| Directory | Purpose | Ownership | Expected Contents |
|---|---|---|---|
| `.claude-plugin/` | Plugin manifest only | Plugin maintainer | `plugin.json` |
| `skills/` | Reusable domain knowledge | Domain leads | `SKILL.md` per skill, supporting assets — auto-discovered (flat layout verified; domain-nested layout was confirmed undiscoverable and was fixed) |
| `agents/` | Reasoning specialists | Architecture lead | One flat `<name>.md` per agent — auto-discovered, verified |
| `commands/` | User-facing slash commands | Product/engineering | One real `<name>.md` per command — auto-discovered, verified |
| `hooks/` | Event-driven governance | Platform/governance | One `hooks.json` binding all hooks to real events — auto-discovered |
| `mcp/` | External system integrations | Platform engineering | `.mcp.json` at repo root (deferred); this directory holds supporting assets |
| `lsp/` | Code intelligence integrations | Engineering | `.lsp.json` at repo root (deferred); this directory holds supporting assets |
| `scripts/` | Shell scripts invoked by hooks/commands | Engineering | `<action>-<noun>.sh`, referenced directly — no discovery mechanism, not "Tools" (that term means MCP-exposed tools in real Claude Code) |
| `bin/` | PATH executables | Platform engineering | Executables for Bash tool |

---

## SDLC Artifact Framework

The plugin drives products through eight sequential, gate-controlled phases. Each phase has defined inputs, outputs, and applicable methodologies.

### Phase Overview

```
Strategy → Ideate → Design → Implement → Data → Quality → Deploy → Customer Validation
```

### Phase Detail

| Phase | Primary Artifacts | Methodologies Applied |
|---|---|---|
| **Strategy** | Vision, Strategy Kernel, OKRs, Roadmap, GTM | Strategy Kernel (Rumelt), Impact Mapping, OKRs, JTBD, North Star Metric |
| **Ideate** | Functional Requirements, NFRs, Backlog, Sequencing | User Story Mapping, Example Mapping, Domain Storytelling |
| **Design** | Enterprise Architecture, UX, Data Architecture, Distributed System Design, Security, Compliance | DDD, Bounded Contexts, CQRS, Event Storming, Event Modeling, API-First, Contract-First |
| **Implement** | Coding Standards, Repo Structure, Unit/Contract/Integration/E2E/Performance/Load/Security/Compliance Tests, Application Code | TDD, BDD, SOLID, SRP, DRY, Event-Driven Architecture |
| **Data** | Analytics, Reporting, Dashboards, Data Storytelling | Data Lineage, Data Provenance, Data Lifecycle Management |
| **Quality** | Test Execution Reports, Regression Results, Threat Model Analysis, Compliance Assessment | Specification by Example, Continuous Testing, Shift Left Testing |
| **Deploy** | CI Pipeline, CD Pipeline, Build Promotion, Multi-Tenancy Configuration, Pipeline-of-Pipelines | GitOps, IaC, Feature Flags, Progressive Delivery, Blue-Green, Canary |
| **Customer Validation** | UAT Plans, UAT Results, Acceptance Sign-off | BDD Acceptance Criteria, Outcome-Driven Development |

### Artifact Relationships

```mermaid
flowchart TD
    S[Strategy\nVision · Roadmap · GTM]
    I[Ideate\nRequirements · Backlog · NFRs]
    D[Design\nArchitecture · UX · Data · Security]
    Impl[Implement\nCode · Tests · Standards]
    Dt[Data\nAnalytics · Dashboards]
    Q[Quality\nTest Execution · Reports]
    Dep[Deploy\nCI/CD · Multi-Tenancy]
    CV[Customer Validation\nUAT · Sign-off]

    S --> I --> D --> Impl --> Dt
    Impl --> Q --> Dep --> CV
```

> Every phase gates the next. A phase artifact that violates an applicable methodology is a defect and must be corrected before the phase gate opens.

---

## Artifact Standards

### Naming Conventions

All component names must conform to the following pattern:

```regex
^[a-z0-9]+(-[a-z0-9]+)*$
```

| Component | Convention | Examples |
|---|---|---|
| Skills | domain-noun or action-noun | `requirements-analysis`, `aggregate-design`, `go-chi-handler` |
| Agents | role-noun | `requirements-analyst`, `enterprise-architect`, `backend-engineer` |
| Commands | `sdlc-<verb-or-noun>` | `sdlc-start`, `sdlc-implement`, `sdlc-adr` |
| Hooks | validate/check/enforce/tdd + noun | `pre-phase-advance`, `tdd-gate`, `terminology-drift-detector` |
| MCP Servers | system-mcp | `github-mcp`, `jira-mcp`, `postgres-mcp` |
| LSP Integrations | language-lsp | `go-lsp`, `typescript-lsp`, `terraform-lsp` |
| Scripts | `<action>-<noun>.sh` | `validate-artifact-structure.sh`, `generate-artifact-id.sh` |

### Folder Conventions

- **Skills**: one folder per skill, flat (`skills/<name>/`) — no domain subdirectory, that structure is not discoverable by Claude Code (confirmed empirically); folder name matches the `name` field in frontmatter exactly; supporting files live inside it
- **Agents**: flat — `agents/<name>.md`, no folder, no subdirectory. This is a real Claude Code discovery requirement, not a style choice.
- **Commands**: flat — `commands/<name>.md`, no folder
- **Hooks**: no per-hook file at all — one entry in `hooks/hooks.json`
- File references (in skills) use relative paths from the component root, one level deep

### Frontmatter — Required Fields by Component Type

#### Skill Frontmatter

Canonical schema (all fields required, in this order — see CLAUDE.md, Component Frontmatter):

| Field | Constraints |
|---|---|
| `name` | Max 64 chars, lowercase-hyphenated, matches directory name |
| `description` | Max 1024 chars |
| `version` | Semantic version |
| `phase` | SDLC phase the skill serves, or `cross-cutting` |
| `owner` | Owning agent role |
| `created` | ISO date of first commit |
| `tags` | Searchable keywords; first tag is the phase |

Plus three **manifest fields** authored on every skill since Architecture Review P2 (placed after `tags:`) — the non-derivable inputs to the derived component catalog:

| Field | Constraints |
|---|---|
| `produces` | The artifact the skill yields, as an artifact noun (e.g. `adr-authoring` → `architecture-decision-record`); a list when a skill genuinely yields more than one |
| `domain` | Logical grouping — a tag, never a path. One of `architecture · backend · data · discovery · domain-modeling · frontend · governance · observability · platform · security · strategy · testing · ux · validation` |
| `status` | `experimental` \| `stable` \| `complete` |

An optional `related:` field (other skills the body references in prose) may also be present.

#### Agent Frontmatter

Canonical schema (all fields required, in this order — see CLAUDE.md, Component Frontmatter):

| Field | Constraints |
|---|---|
| `name` | Max 64 chars, lowercase-hyphenated, matches directory name |
| `description` | Max 1024 chars |
| `role` | Primary responsibility, one line |
| `version` | Semantic version |
| `phase` | Primary SDLC phase(s) the agent drives |
| `owner` | Maintainer (`shafi`) |
| `created` | ISO date of first commit |
| `inputs` | Expected input artifacts |
| `outputs` | Produced artifacts |
| `skills` | Skills preloaded in full — always includes `glossary-management`, `methodology-review` and `memory-recall` |
| `tools` | Always `[Read, Write, Edit, Glob, Grep, Bash, Skill]` — Claude Code treats `tools:` as an allow-list, so a shorter list removes tools (#1254) |
| `tags` | Searchable keywords |

#### Command Frontmatter

Commands are single files (`commands/<name>.md`), invoked as `/<name>`. Frontmatter is the real Claude Code slash-command schema — not the Skill/Agent shape above:

| Field | Required | Constraints |
|---|---|---|
| `description` | Yes | Shown in `/help`; Claude also uses it to decide whether to invoke the command automatically |
| `argument-hint` | No | Describes positional arguments, e.g. `[problem-statement]` |
| `allowed-tools` | No | Restricts which tools the command may use, e.g. `Read, Grep, Agent` |
| `model` | No | Overrides the default model for this command's turn |
| `disable-model-invocation` | No | `true` = only runs when a user explicitly types `/<name>`, never auto-invoked |

The body is a prompt, not a workflow spec: it instructs Claude what to read (`sdlc-context.json`, upstream artifacts) and which agent to invoke via the Agent tool, with `$ARGUMENTS` or `$0`/`$1`... substituting user input. A command cannot programmatically call an agent — only instruct Claude to do so.

#### Hook Configuration

Hooks are not per-file, frontmatter'd documents — there is no `HOOK.md`. All hooks for the plugin are entries in one file, `hooks/hooks.json`, using the same schema as the `hooks` key in `settings.json`:

```json
{
  "hooks": {
    "PreToolUse": [
      { "matcher": "Write", "hooks": [
        { "type": "command", "command": "\"${CLAUDE_PLUGIN_ROOT}\"/scripts/validate-artifact-structure.sh", "timeout": 10 }
      ]}
    ]
  }
}
```

Real event names: `PreToolUse`, `PostToolUse`, `UserPromptSubmit`, `Stop`, `SubagentStop`, `SessionStart`, `SessionEnd`, `PreCompact`, `Notification`, `PermissionRequest`, `PermissionDenied`. A `matcher` selects the tool name (exact string or regex). Each hook has one or more handlers:

| Handler type | What it does |
|---|---|
| `command` | Runs a script (JSON on stdin); exit 0/2/other = success/block/non-blocking error |
| `prompt` | A single-turn LLM judgment call — the right choice for checks that require interpretation (e.g. consulting `methodology-review`'s criteria) |
| `agent` | A full subagent with tool access, for checks that need to read multiple files |
| `http` / `mcp_tool` | Calls an external endpoint or an MCP-server tool |

There is no `before-file-create`/`after-agent`-style lifecycle — those events do not exist in Claude Code.

#### MCP Server Frontmatter

| Field | Required | Constraints |
|---|---|---|
| `name` | Yes | Lowercase, hyphenated |
| `description` | Yes | Max 1024 chars |
| `version` | Yes | Semantic version |
| `category` | Yes | Integration category |
| `authentication` | Yes | Authentication mechanism |
| `authorization` | Yes | Access model |
| `capabilities` | Yes | Exposed capabilities |
| `dependencies` | No | External dependencies |
| `owner` | No | Maintainer |
| `tags` | No | Search keywords |

#### LSP Frontmatter

| Field | Required | Constraints |
|---|---|---|
| `name` | Yes | Lowercase, hyphenated |
| `description` | Yes | Max 1024 chars |
| `version` | Yes | Semantic version |
| `language` | Yes | Supported language |
| `implementation` | Yes | LSP implementation |
| `capabilities` | Yes | Supported features |
| `dependencies` | No | Runtime dependencies |
| `owner` | No | Maintainer |
| `tags` | No | Search keywords |

#### Scripts

Scripts (`scripts/*.sh`) have no frontmatter and no discovery mechanism — they are plain shell scripts run only when a hook's `command` handler or a command's prompt body (via the Bash tool) invokes them directly. Convention: a header comment stating name, purpose, and expected stdin/exit-code contract, since that documents the same information frontmatter would.

### Versioning Conventions

All components use **semantic versioning**: `MAJOR.MINOR.PATCH`

---

## Documentation Standards

### Markdown Structure

- Use H1 (`#`) for component title only
- Use H2 (`##`) for major sections
- Use H3 (`###`) for subsections
- Use H4 (`####`) for detail items
- Every major section must be reachable from the Table of Contents
- Internal anchor links use GitHub-style lowercase slugs

### File Length

| Component | Recommended Max |
|---|---|
| `SKILL.md` | ~200 lines below the frontmatter — a split candidate, not a hard block |
| `agents/<name>.md` | 500 lines |
| `commands/<name>.md` | 100 lines — a prompt, not a spec document |
| `hooks/hooks.json` | No line limit; keep one entry per hook, matchers narrow |
| `MCP.md` | 500 lines |
| `LSP.md` | 500 lines |
| `scripts/*.sh` | 150 lines — a script doing more than that should be split |

When a skill's content exceeds its limit, move it into the folder its kind belongs in (see Progressive Disclosure) and point to it from `SKILL.md`; an agent moves knowledge into a skill.

### Progressive Disclosure

This is real for Skills and, loosely, Commands — not for Hooks or Scripts, which aren't "loaded into context" at all:

| Component | What's always visible | What loads on demand |
|---|---|---|
| Skill | `description` (helps Claude decide when to consult it) | Full `SKILL.md` body, when the skill is used |
| Command | `description` (shown in `/help`) | The prompt body, only when the command is invoked |
| Hook | Nothing — hooks are registered triggers, not context | The handler runs (script/prompt/agent) only when its event and matcher fire |
| Script | Nothing | Runs only when a hook or command invokes it directly |

A skill's own content loads in tiers too: `SKILL.md` on every match, and its optional folders only when the body points to them — each pointer saying *when*:

| Folder | Holds | Opened when |
|---|---|---|
| `references/` | Documentation and standards to look up | The body says to consult it |
| `resources/` | Rule sets and schemas the output is cross-checked against | Before handing off |
| `templates/` | Skeletons copied and filled | Producing the artifact |
| `examples/` | Input → output demonstrations, simple → enterprise | Edge cases and harder variants |
| `steps/` | One file per stage of a long procedure | One stage at a time |
| `scripts/` | Deterministic executables, each tested | The procedure says to run one |
| `assets/` | Media, env/property files, metadata schemas | The procedure needs the file |

Pointers are relative and start with `./`; no folder is created empty. `scripts/lint-skill-layout.py` checks it, and `skills/skill-authoring-standards/` is the full rubric.

### Body Structure by Component

**Skills** — Step-by-step instructions, examples, edge cases. Knowledge only; no reasoning.

**Agents** — Purpose, Responsibilities, Non-Responsibilities, Inputs, Outputs, Decision Process, Workflow, Escalation Rules, Examples, Edge Cases.

**Commands** — A prompt, not a spec document: what to read (`sdlc-context.json`, upstream artifacts), what to check before proceeding, which agent to invoke via the Agent tool and with what context, what to report back. `$ARGUMENTS`/`$0`/`$1` substitute user input.

**Hooks** — Not prose at all: a `hooks.json` entry (event, matcher, handler type, handler payload). The "purpose," "trigger condition," and "failure handling" a HOOK.md would have described are instead: the event+matcher (trigger), the handler itself (logic), and the exit code / `permissionDecision` (failure handling).

**MCP Servers** — Purpose, Supported Systems, Authentication, Authorization, Available Tools, Request/Response Schemas, Error Handling, Rate Limits, Security Considerations, Examples.

**LSP Integrations** — Purpose, Supported Languages, Capabilities, Configuration, Workspace Requirements, Diagnostics, Limitations, Performance Considerations, Examples.

**Scripts** — A header comment (name, purpose, stdin/exit-code contract), then the implementation. No formal section structure beyond that.

---

## Repository Governance

### Ownership Model

| Component | Ownership |
|---|---|
| Plugin manifest | Plugin maintainer |
| Skills | Domain subject-matter lead |
| Agents | Architecture lead |
| Commands | Product/engineering lead |
| Hooks | Platform/governance lead |
| MCP servers | Platform engineering |
| LSP integrations | Engineering |
| Scripts | Engineering |
| Glossary / Ubiquitous Language | Architecture lead |

### Methodology Enforcement

The following methodologies are **non-negotiable**. Their absence in any artifact where they are applicable is a defect:

- **Domain-Driven Design** — Ubiquitous Language, Bounded Contexts, Domain Events
- **Event Storming** — Applied during Design phase
- **Test-Driven Development** — Applied during Implement phase
- **Behavior-Driven Development** — Applied during Implement and Quality phases
- **SOLID** — Applied across all code artifacts

### Change Management

- No artifact is final until it passes its governance hook validation
- Changes to canonical glossary terms require architecture lead approval
- Cross-component changes (e.g., renaming a skill referenced by multiple agents) require coordinated update of all referencing components
- Backward compatibility must be maintained or explicitly broken with versioning

### Contribution Process

1. Open a discussion for new component additions before creating files
2. Create the component in the correct directory following naming conventions
3. Complete all required frontmatter fields
4. Validate against the component schema
5. Submit for peer review
6. Obtain approval from the relevant component owner
7. Merge

### Approval Process

| Change Type | Required Approvers |
|---|---|
| New skill | Domain lead |
| New agent | Architecture lead |
| New command | Product lead + engineering lead |
| New hook | Platform lead |
| Glossary change | Architecture lead |
| Breaking change | All relevant leads |

---

## AI-Assisted Development Standards

### Component Architecture

The SDLC Artifact Factory is built on seven distinct component types. Each has a single, clearly bounded responsibility.

```
Skills     = Expertise        (knowledge, guidance, standards)
Agents     = Reasoning        (decisions, analysis, recommendations)
Commands   = Workflows        (user-facing orchestration)
Hooks      = Lifecycle        (event-driven automation, governance)
Scripts    = Actions          (atomic, deterministic execution — not "Tools"; that word means MCP-exposed tools)
MCP        = Integrations     (external system access)
LSP        = Code Intelligence (language-aware analysis)
```

### Component Hierarchy

```
User
  ↓
Command (a prompt instructing Claude what to do)
  ↓
Agent ──── Skill
  ↓
Script (via Bash)
  ↓
MCP / LSP

Hook ──── Script (command handler) or ──── Agent / Skill (prompt/agent handler)
```

---

### Skills

**Definition:** Reusable, loadable units of domain expertise. Skills hold knowledge and guidance. They do not reason, decide, or execute.

**When to create a Skill:**
- You need to teach Claude a methodology, standard, or domain convention
- You have knowledge that multiple agents or commands need
- You are encoding a best practice that must remain consistent across the plugin

**Key constraints:**
- Skills do not contain reasoning or decision-making logic
- `SKILL.md` stays lean (~200 lines below the frontmatter); detail moves to the folder its kind belongs in, with a `./` pointer saying when to read it
- Where a `research/` book informs the content, it is named in the prose and listed in `sources:`
- Behaviour is proven by evals at `evals/<skill>/` that beat the no-plugin baseline

**Example skills from this domain:**

```text
requirements-analysis
api-design
prd-authoring
event-storming-facilitation
tdd-standards
bdd-standards
ddd-patterns
ubiquitous-language
```

---

### Agents

**Definition:** Autonomous specialists that reason, decide, and act within a well-defined domain. Agents use skills for knowledge and tools for action.

**When to create an Agent:**
- You need to analyze inputs and make decisions
- You need specialized reasoning that must not overlap with other agents
- You need a composable reasoning unit that can be called from multiple commands

**Key constraints:**
- One agent = one class of problems
- Agents must not store domain knowledge — that belongs in Skills
- Agents must define explicit inputs, outputs, and completion criteria

**Agent design rules:**
- Define what it owns and what it does **not** own
- Document trigger conditions and completion criteria
- Remain reusable across projects; avoid product-specific logic

**The built agent roster:**

```text
product-strategist      requirements-analyst    domain-modeler
enterprise-architect    ux-architect            data-architect
security-architect      security-engineer       backend-engineer
frontend-engineer       test-strategist         platform-engineer
data-engineer
```

Planned: `ai-ml-architect` (deferred until a product requires ML).

**Agent file structure — flat, one file per agent, no subdirectory** (this is real Claude Code discovery, verified by loading the plugin and inspecting its component inventory — a nested `agents/<name>/AGENT.md` is not discovered):

```
agents/
└── enterprise-architect.md
```

---

### Commands

**Definition:** User-facing, orchestration-layer workflows — a real Claude Code slash command, one file per command, invoked directly by the user. The command's prompt body instructs Claude to read context, gather what a downstream agent needs, and invoke that agent via the Agent tool. Commands do not orchestrate programmatically — they can only instruct Claude to, so the prompt must be concrete and unambiguous.

**When to create a Command:**
- You need a repeatable, user-invokable entry point into a phase or a cross-cutting operation
- You are directing Claude to invoke one or more agents in a specific sequence
- You need input the user provides at invocation time (`argument-hint`, `$ARGUMENTS`)

**Key constraints:**
- Commands do not contain domain knowledge — that belongs in Skills, which the invoked agent consults
- Commands do not duplicate agent behavior — they direct Claude to the agent, they don't re-implement its reasoning
- The prompt states what to read before proceeding, what to invoke, and what to report back
- No frontmatter field named `category`, `inputs`, `outputs`, `agents`, `skills`, `tools`, or `mcp-servers` exists for commands — see Command Frontmatter above for the real schema

**This plugin's commands** (`/sdlc-<verb-or-noun>`, matching the Naming Conventions table):

```text
/sdlc-start        /sdlc-strategy     /sdlc-ideate
/sdlc-design       /sdlc-implement    /sdlc-data
/sdlc-quality      /sdlc-deploy       /sdlc-validate
/sdlc-status       /sdlc-next
/sdlc-event-storm  /sdlc-adr          /sdlc-review       /sdlc-artifact
/sdlc-memory-install
```

**File structure — one file per command, no subdirectory:**

```
commands/
├── sdlc-start.md
├── sdlc-strategy.md
└── ...
```

---

### Hooks

**Definition:** Event-driven automation bound to real Claude Code tool-use and session events. Hooks enforce governance, validate artifacts, and automate repetitive checks. All of this plugin's hooks live as entries in one file, `hooks/hooks.json` — there is no per-hook file or directory.

**When to create a Hook:**
- You need to enforce a standard automatically when a specific tool runs (e.g. every `Write`)
- You need to validate an artifact before or after it is saved
- You need to block an action when a required condition is not met

**Key constraints:**
- Hooks must not contain business logic — that belongs in Skills, Agents, or Commands. A judgment-based hook (methodology compliance, terminology drift) delegates to a `prompt`- or `agent`-type handler that consults the relevant skill; it does not reimplement the skill's criteria in a script.
- `command`-type hooks (scripts) target a self-imposed <2s, idempotent, deterministic — this plugin's own discipline, not a platform limit (Claude Code's real default timeout is far longer)
- Hooks must fail clearly: a `command` handler exits 2 with an actionable stderr message; a `prompt`/`agent` handler returns a `reason` explaining the block

**Real event names** (the complete set — there is no `before-file-create`/`after-agent`; those never existed):

```text
PreToolUse       PostToolUse
UserPromptSubmit Stop            SubagentStop
SessionStart     SessionEnd      PreCompact
Notification     PermissionRequest  PermissionDenied
```

**Handler types** — a hook entry can use any of these, chosen per hook:

| Type | What runs | Best for |
|---|---|---|
| `command` | A script under `scripts/`, JSON on stdin | Deterministic checks: does a file exist, does a pattern match |
| `prompt` | A single-turn LLM judgment | Interpretive checks: does this artifact apply DDD correctly |
| `agent` | A full subagent with tool access | Checks needing to read multiple files to decide |
| `http` / `mcp_tool` | An external endpoint or MCP tool | Out of scope for this plugin currently |

**Decision contract:** `command` handlers signal via exit code (0 = pass, 2 = block with stderr as the reason, other = non-blocking error) or JSON on stdout (`hookSpecificOutput.permissionDecision: allow/deny/ask` for `PreToolUse`; top-level `decision: "block"` + `reason` for most other events). `prompt`/`agent` handlers return the same JSON shape.

**File structure:**

```
hooks/
└── hooks.json          # every hook binding, keyed by event
scripts/
├── validate-artifact-structure.sh   # backs the corresponding command-type hook
└── ...
```

---

### MCP Servers

**Definition:** Standardized integration boundaries that provide controlled access to external systems, APIs, databases, and services. MCP servers expose capabilities as discrete tools; they do not contain business logic or workflows.

**When to create an MCP Server:**
- You need to access an external system (GitHub, Jira, a database, a cloud API)
- You need a reusable, governed integration point used by multiple agents or commands

**Key constraints:**
- Each MCP server owns one integration domain
- Capabilities are atomic (e.g., `get_issue`, `create_pr`) — not workflows
- All capabilities must declare required permissions
- Secrets must never be stored in source control
- All MCP calls must be audit-logged
- Multi-tenant MCPs must enforce tenant isolation

**Authentication methods:**

```text
OAuth               API Key
Service Account     Certificate-Based
```

**Standard response envelope:**

```json
// Success
{ "status": "success", "data": {} }

// Failure
{ "status": "error", "code": "PERMISSION_DENIED", "message": "..." }
```

**MCP subdirectory structure:**

```
mcp/
└── github-mcp/
    ├── MCP.md
    ├── server/
    ├── tools/
    ├── schemas/
    ├── examples/
    ├── security/
    └── tests/
```

---

### LSP Integrations

**Definition:** Language Server Protocol integrations that provide language-aware code intelligence — parsing, indexing, navigation, diagnostics, refactoring, and semantic analysis. LSPs are code intelligence components, not business logic.

**When to create an LSP Integration:**
- You need language-aware code navigation, diagnostics, or analysis
- You need symbol discovery, go-to-definition, or cross-file analysis for a specific language

**Key constraints:**
- One LSP per language or tightly related language family
- Use established language servers (e.g., `gopls`, `typescript-language-server`, `pyright`) whenever possible
- LSPs must not execute arbitrary code or modify source without explicit approval

**Approved LSP implementations:**

| Language | Implementation |
|---|---|
| Go | `gopls` |
| TypeScript/JavaScript | `typescript-language-server` |
| Python | `pyright` |
| Java | `jdtls` |
| C# | `omnisharp` |
| Rust | `rust-analyzer` |

**LSP subdirectory structure:**

```
lsp/
└── go-lsp/
    ├── LSP.md
    ├── config/
    ├── schemas/
    ├── diagnostics/
    └── tests/
```

---

### Scripts

**Definition:** Plain shell scripts, the lowest-level executable building blocks — atomic, stateless, deterministic, one action each. **Not** a first-class Claude Code component: "Tools" in real Claude Code vocabulary means MCP-server-exposed tools specifically. A script has no discovery mechanism; it runs only when a hook's `command` handler or a command's prompt body (via Bash) invokes it directly by path.

**When to create a Script:**
- A `command`-type hook needs deterministic logic (does this file exist, does this pattern match)
- The same small check is needed by more than one hook or command, so it's worth factoring out

**Key constraints:**
- One script = one action, invoked by exact path (use `${CLAUDE_PLUGIN_ROOT}/scripts/<name>.sh`, never a relative path)
- Scripts must not maintain state between invocations
- Scripts must not make business decisions — judgment-based checks are `prompt`/`agent`-type hooks instead, consulting a skill
- A script reads JSON on stdin (when invoked as a hook handler) and signals via exit code: `0` pass, `2` block (with an actionable message on stderr), other = non-blocking error

**This plugin's planned scripts:**

| Script | Purpose |
|---|---|
| `validate-artifact-structure.sh` | Frontmatter and required sections present before an artifact is saved |
| `validate-openapi-contract.sh` | OpenAPI spec is well-formed |
| `validate-event-schema.sh` | Domain Event schema is well-formed |
| `check-methodology-compliance.sh` | Deterministic sub-checks only (e.g. does a test file exist) — interpretive checks are `prompt`-type hooks |
| `generate-artifact-id.sh` | Produces the `<product-slug>-<type>-<sequence>` ID from `artifact-manifest` |
| `cross-reference-checker.sh` | Every skill/agent a file references by backtick name exists on disk |

---

### Component Selection Guide

Use this matrix before creating any new component.

#### Decision Tree

```text
Is it knowledge or guidance?            → Skill
Does it make decisions?                 → Agent
Is it a user-facing slash command?      → Command
Is it triggered by a real Claude Code event (PreToolUse, Stop, ...)? → Hook
Is it a deterministic action a hook or command invokes by path? → Script
Does it connect to an external system?  → MCP
Does it understand source code?         → LSP
```

#### Selection Matrix

| If You Need To... | Create |
|---|---|
| Teach Claude how to write a vision statement | Skill |
| Teach Claude API design standards | Skill |
| Review requirements and make decisions | Agent |
| Analyze architecture trade-offs | Agent |
| Give the user a `/sdlc-ideate` entry point that invokes requirements-analyst | Command |
| Give the user a `/sdlc-adr` entry point | Command |
| Validate frontmatter on every `Write` (PreToolUse) | Hook |
| Enforce naming conventions before a save | Hook |
| Check an OpenAPI file is well-formed, called from a hook | Script |
| Generate a unique artifact ID, called from a hook | Script |
| Access GitHub | MCP |
| Access Jira | MCP |
| Navigate Go code | LSP |
| Find references in TypeScript | LSP |

#### Responsibility Matrix

| Responsibility | Skill | Agent | Command | Hook | Script | MCP | LSP |
|---|---|---|---|---|---|---|---|
| Domain Knowledge | ✓ | | | | | | |
| Decision Making | | ✓ | | | | | |
| Workflow Execution | | | ✓ | | | | |
| Lifecycle Governance | | | | ✓ | | | |
| Action Execution | | | | | ✓ | | |
| External Integration | | | | | | ✓ | |
| Code Analysis | | | | | | | ✓ |

#### Anti-Patterns to Avoid

| Anti-Pattern | Correct Assignment |
|---|---|
| Skill that evaluates options and recommends one | Move reasoning to an Agent |
| Agent containing 5000 lines of domain standards | Move knowledge to a Skill |
| Command containing full methodology documentation | Move methodology to a Skill |
| Script that makes release strategy decisions | Move business decisions to an Agent |
| MCP that implements a release workflow | Move to a Command; MCP provides only atomic operations |
| Hook that runs a full architecture review | Move to an Agent (invoked via an `agent`-type hook handler, or a Command); a `command`-type hook only runs a deterministic script |
| LSP that validates sprint documentation | Move to a Hook or Script |

---

## Architectural Principles

### Design Principles

The following principles govern every artifact and component produced by or for this plugin. Their absence where applicable is a defect.

**Domain-Driven Design**
- Ubiquitous Language is maintained across all artifacts
- Bounded Contexts are explicit and respected
- Domain Events are the primary integration mechanism

**SOLID**
- Single Responsibility: every component does one thing
- Open/Closed: extend through new components, not by modifying existing ones
- Liskov Substitution: substitutable components must honor contracts
- Interface Segregation: expose minimal, focused interfaces
- Dependency Inversion: depend on abstractions, not implementations

**API & Contract Design**
- API-First Design: interfaces defined before implementation
- Contract-First Design: consumer contracts drive provider design
- Consumer-Driven Contracts: backward compatibility is maintained or explicitly versioned
- OpenAPI: all HTTP APIs produce valid OpenAPI specifications

**Event-Driven & Distributed Patterns**
- Event Choreography over orchestration where appropriate
- Idempotency on all event handlers
- Transactional Outbox for reliable event publishing
- Dead Letter Queue on all consumers
- Circuit Breaker and Retry with Backoff on all external calls

### Modularity Principles

- No component has a dependency it doesn't declare
- Skills are self-contained; they do not call agents
- Agents do not duplicate skill content
- Commands do not embed domain knowledge
- Hooks do not run workflows

### Scalability Principles

- All components are horizontally composable
- State lives in external systems, not in agents or tools
- MCP servers are the only integration boundary to external systems
- Rate limits are documented per MCP capability

### Maintainability Principles

- Ubiquitous language does not drift between components
- One naming convention, applied everywhere
- Progressive disclosure — detailed content moves into the skill folder its kind belongs in as components grow
- Every component has a `tests/` directory

---

## Contributor Guide

### Before Contributing

1. Read this README in full
2. Read the [Component Selection Guide](#component-selection-guide)
3. Read the [Artifact Standards](#artifact-standards)
4. Confirm the component type you intend to create is not already covered
5. Confirm naming follows the [Naming Conventions](#naming-conventions)
6. Review the [Glossary](#glossary) and use only defined terms

### Creating New Artifacts

1. Determine the correct component type using the [Decision Tree](#decision-tree)
2. Skills: create `skills/<name>/SKILL.md` — flat, no domain subdirectory. Agents: create `agents/<name>.md` directly — no subdirectory. Commands: create `commands/<name>.md` directly — no subdirectory. Hooks: add an entry to `hooks/hooks.json`. Scripts: add `scripts/<name>.sh`.
3. Complete all required frontmatter fields for that component type (see [Frontmatter — Required Fields by Component Type](#frontmatter--required-fields-by-component-type))
4. Follow the body structure for that component type
5. Keep `SKILL.md` lean (~200 lines) and agent files under 500 lines; move skill detail into the right folder
6. Validate frontmatter and naming before submitting; for commands/hooks/scripts, actually invoke them and confirm they work

### Updating Existing Artifacts

1. Identify all components that reference the artifact being updated
2. Update references in all dependent components
3. Increment the semantic version
4. If a breaking change: bump MAJOR version and document in `CHANGELOG.md`
5. Do not remove content without confirming it is not referenced elsewhere

### Pull Requests

- One component or logical change per PR
- PR title format: `[component-type] action: short description`
- Link to the component file(s) changed
- Describe why the change was made, not just what changed

### Reviews

Every PR requires:
- Frontmatter validation (naming, required fields)
- Body structure check (required sections present)
- Methodology check (applicable methodologies are applied)
- Glossary check (only canonical terms used)
- Cross-reference check (all referenced components exist)

### Acceptance Criteria

A component is accepted when:
- All required frontmatter fields are present and valid
- All required body sections are present and non-empty
- Applicable methodologies are applied (not just mentioned)
- All referenced skills, agents, commands, tools, and MCP servers exist
- Naming follows the convention
- File length is within limits or overflow is in the right skill folder (`lint-skill-layout` is clean)
- Tests are defined

---

## Repository Workflows

### Authoring Workflow

```mermaid
flowchart LR
    A[Identify\nComponent Need] --> B[Select\nComponent Type]
    B --> C[Create\nDirectory & File]
    C --> D[Complete\nFrontmatter]
    D --> E[Write\nBody Content]
    E --> F[Validate\nSchema]
    F --> G{Valid?}
    G -- No --> D
    G -- Yes --> H[Submit\nPR]
```

### Review Workflow

```mermaid
flowchart LR
    H[PR Submitted] --> I[Automated\nHook Validation]
    I --> J{Hooks\nPass?}
    J -- No --> K[Author\nFixes Issues]
    K --> I
    J -- Yes --> L[Peer Review]
    L --> M{Approved?}
    M -- No --> N[Revisions\nRequested]
    N --> L
    M -- Yes --> O[Merge]
```

### Phase Gate Workflow

```mermaid
flowchart LR
    P1[Phase N\nArtifacts] --> V1[Governance\nHook Validation]
    V1 --> G1{Gate\nPassed?}
    G1 -- No --> F1[Defect\nResolution]
    F1 --> V1
    G1 -- Yes --> P2[Phase N+1\nBegins]
```

### Artifact Lifecycle

```mermaid
flowchart TD
    Draft --> Review
    Review --> Validation
    Validation --> Approved
    Approved --> Active
    Active --> Deprecated
    Deprecated --> Archived
```

---

## Standards Reference

### Methodology Standards

| Methodology | Phase(s) Where Required | Key Artifacts |
|---|---|---|
| Domain-Driven Design | Design, Implement | Bounded Context Map, Ubiquitous Language Glossary, Domain Event Catalog |
| Event Storming | Design | Event Storm Board, Domain Model |
| TDD | Implement | Test-first unit/integration/contract tests |
| BDD | Implement, Quality | Feature files, Acceptance Scenarios |
| SOLID | Implement | Code review checklist, Architecture Review Agent output |

### Vocabulary Standards

The canonical glossary (see [Glossary](#glossary)) is the authoritative source for all terminology. Every agent, skill, hook, command, MCP, and LSP must use only canonical terms when referring to domain concepts.

### Security Standards

All components must adhere to:
- **Security by Design**: security requirements defined at the Design phase
- **Principle of Least Privilege**: every MCP capability declares minimum required permissions
- **Zero Trust Architecture**: no implicit trust between components
- **Secrets Management**: secrets never stored in source control; injected via secure stores
- **Audit Logging**: all MCP calls are logged (timestamp, caller, capability, result); secrets are never logged

### Multi-Tenancy Standards

Any component that supports multiple tenants must enforce:
- Tenant isolation (no cross-tenant access)
- Tenant context validation on every request
- Tenant-scoped permissions
- Tenant-specific audit trails
- No shared credentials between tenants

### Testing Standards

| Test Type | Phase | Methodology |
|---|---|---|
| Unit | Implement | TDD |
| Integration | Implement | TDD |
| Contract | Implement | Consumer-Driven Contracts, TDD |
| Component | Implement | TDD |
| End-to-End | Implement, Quality | BDD |
| Acceptance | Quality, Customer Validation | BDD, Specification by Example |
| Performance | Quality | Load profiles defined during Design |
| Load | Quality | Capacity plan from Design phase |
| Security | Quality | Threat model from Design phase |
| Compliance | Quality | Compliance requirements from Design phase |
| Chaos | Quality | Resilience requirements from Design phase |
| Mutation | Quality | Validates test quality |
| Regression | Quality, Deploy | Full suite re-execution |

---

## Future Repository Evolution

### Delivered So Far

- **Skills:** 186, flat under `skills/<name>/SKILL.md` — verified discoverable. All 186 carry `produces`/`domain`/`status` manifest fields (Architecture Review P2). Domain grouping (15 domains — strategy (8), discovery (11), domain-modeling (9), architecture (9), security (9), ux (4), data-architecture (7), backend-engineering (16), observability (7 — instrumentation + stack), frontend-engineering (14), test-engineering (12), platform (12), data-analytics (7), validation (5), governance (6)) survives as a logical tag in `sdlc-context.json`'s `skill_domains`, not as a directory.
- **Agents:** 13 of 13 — product-strategist, requirements-analyst (Ideate + Customer Validation), domain-modeler, enterprise-architect, ux-architect, data-architect, security-architect, security-engineer, backend-engineer, frontend-engineer, test-strategist, platform-engineer, data-engineer. Flat `agents/<name>.md`, verified discoverable.
- **Commands:** 16 of 16 — all phase-driver, navigation, and cross-cutting commands, verified discoverable and one verified by live invocation (`/sdlc-memory-install`, added by #1568, has not been run in a live session).
- **Hooks:** 7 real hooks in `hooks/hooks.json` (9 originally planned, 3 consolidated into 1 once bound to a real event — see CHANGELOG), backed by 6 scripts under `scripts/`. Every hook and every script individually triggered and its outcome verified, not just read — 3 real bugs found and fixed in the process.
- **Schemas:** 7 total (Draft 2020-12). `schemas/sdlc-config.schema.json` and `schemas/sdlc-manifest.schema.json` formalize the two governance skills' shapes. Five component-frontmatter schemas (`skill`, `agent`, `command`, `hook`, `workflow`) were added during Architecture Review P1 and are validated by `scripts/lint-all.sh` on every PR. Tested against the real `jsonschema` library.
- **Memory engine:** `scripts/memory/` — a self-contained, OpenViking-parity context/retrieval engine. A repo holding a product gets its own `.sdlc-memory/` with hybrid dense+sparse search (the dense libraries installed only on request), hotness lifecycle scoring, and automatic indexing on artifact writes. `SessionStart` and `UserPromptSubmit` hooks surface orientation automatically each session/turn.

### Planned Components

| Area | Planned Additions |
|---|---|
| Agents | `ai-ml-architect` (deferred until a product requires ML) |
| Scripts | 4 standalone utility scripts (`validate-openapi-contract.sh`, `validate-event-schema.sh`, `generate-artifact-id.sh`, `cross-reference-checker.sh`) — deferred until a command or agent actually needs them |
| MCP Servers | Source control, project management, knowledge management, cloud platforms, data platforms, communication (deferred — defined per product) |

### Delivered Automation

- Automated frontmatter validation on every PR (`scripts/lint-all.sh`, wired into `.github/workflows/governance.yml`)
- Naming convention enforcement (`scripts/naming-convention-enforcer.sh`)
- Cross-reference validation — broken `related:`/`skills:` refs are a blocking gate failure (`scripts/lint-relationships.py`)
- Derived catalog staleness check — `generated/catalog.json` must match the component tree or the gate fails

### Planned Automation

- Phase gate automation (blocking saves/commits when gate conditions are not met — currently enforced by hooks on `Write`, full phase advancement not yet automated)

### Planned Integrations

The following MCP categories are planned based on the source document:

```text
Knowledge Management    → Confluence, Google Drive, SharePoint, Notion
Project Management      → Jira, Azure DevOps, Linear
Source Control          → GitHub, GitLab
Communication           → Slack, Teams
Data Platforms          → PostgreSQL, Elasticsearch, Snowflake, BigQuery
Cloud Platforms         → AWS, Azure, GCP, Kubernetes
```

### Session State Artifact

Delivered as `sdlc-context.json` at the repository root: a structured JSON file capturing project context, working agreements, tech stack, and agent/skill metadata. It is read at the start of every session to restore full context across resets — see the Session Startup rules in `CLAUDE.md`. The former fast-growing log sections (build checklist, decisions, open questions) were migrated to the memory engine and now live as individually retrievable nodes under `sdlc://self/...` in `.sdlc-memory/`.

---

## Frequently Asked Questions

**What is the SDLC Artifact Factory?**
A Claude Code plugin that drives any product through its complete software development lifecycle, from strategy to customer validation, producing real, reviewable artifacts at every phase.

**Who is this for?**
Anyone building software products who wants consistent, methodology-compliant, AI-assisted artifact generation. The primary author is a non-programmer Product Manager relying on Claude Code for all engineering work.

**Is this a code generator?**
It is more than that. It is a full lifecycle orchestrator. It produces strategy documents, architecture diagrams, requirement artifacts, test specifications, code, deployment configurations, and UAT plans — not just code.

**Are DDD, TDD, BDD, Event Storming, and SOLID really non-negotiable?**
Yes. Their absence in any artifact where they are applicable is treated as a defect. This is enforced through governance hooks.

**What does "thin vertical slice" mean?**
Before building broad coverage, the plugin builds one complete end-to-end path: one problem statement carried from Strategy through UAT. This proves the pipeline before scaling.

**What is a Bounded Context?**
A Bounded Context is an explicit boundary within which a Ubiquitous Language and domain model apply consistently. It is a core DDD concept. See the [Glossary](#glossary) for the canonical definition.

**How is the Ubiquitous Language enforced?**
Through the canonical glossary, which is codified as a skill consumed by all agents, and through hooks that validate terminology in artifacts.

**Can I add an agent that handles both architecture and testing?**
No. Agents must have single responsibility. Create separate agents: one for architecture, one for testing.

**Where does business logic live?**
In Skills (as encoded knowledge and standards) and Agents (as reasoning over that knowledge). Commands orchestrate. MCPs integrate. Hooks govern. None of these contain business logic.

**What if a referenced skill or agent does not exist yet?**
Document the dependency in frontmatter. The governance hook will flag it. The missing component becomes a backlog item.

**How do I choose between a Hook and a Command?**
If it runs when a user invokes it → Command. If it runs automatically when an event occurs (file save, commit, agent completion) → Hook.

**What is Consumer-Driven Contract testing?**
A testing approach where the consumer of an API defines the contract it expects, and the provider must satisfy it. This ensures backward compatibility and prevents integration failures.

---

## Glossary

| Term | Definition |
|---|---|
| **Agent** | An autonomous specialist component responsible for reasoning and decisions within a well-defined domain |
| **API Gateway** | An entry point that routes, authenticates, and governs access to backend services |
| **Artifact** | A concrete, reviewable output produced by a phase or component (document, diagram, code, test, report) |
| **Attribute-Based Access Control (ABAC)** | Authorization model that evaluates policies against attributes of users, resources, and environment |
| **Audit Trail** | An immutable chronological record of actions and events for accountability and non-repudiation |
| **Backward Compatibility** | A guarantee that newer versions of an API or contract do not break existing consumers |
| **BDD (Behavior-Driven Development)** | A methodology that defines system behavior in human-readable scenarios (Given/When/Then) before implementation |
| **Blue-Green Deployment** | A deployment strategy that maintains two identical environments to enable zero-downtime releases |
| **Bounded Context** | An explicit boundary within which a Ubiquitous Language and domain model apply consistently |
| **Canary Deployment** | A progressive deployment strategy that routes a small percentage of traffic to a new version |
| **Change Data Capture (CDC)** | A technique for capturing row-level changes in a database as an event stream |
| **Circuit Breaker** | A resilience pattern that stops calling a failing service to prevent cascading failures |
| **Command** | A user-invokable workflow component that orchestrates agents, skills, and tools to produce a defined outcome |
| **Compensating Transaction** | A local transaction that semantically undoes a committed Saga step, run in reverse order when a later step fails |
| **Consumer-Driven Contract** | A contract testing approach where consumers define the expectations they have of providers |
| **CQRS (Command Query Responsibility Segregation)** | A pattern that separates read models from write models |
| **Data Classification** | The process of categorizing data by sensitivity, regulatory scope, and handling requirements |
| **Data Lineage** | The documented path of data from origin through transformation to consumption |
| **Data Provenance** | The documented origin and history of a piece of data |
| **Data Sovereignty** | The principle that data is subject to the laws of the jurisdiction in which it is collected or stored |
| **Dead Letter Queue (DLQ)** | A queue that receives messages that cannot be processed successfully after exhausting retries |
| **Domain** | A sphere of knowledge and activity around which the business logic is organized |
| **Domain Event** | An immutable record of something significant that happened within a Bounded Context |
| **DDD (Domain-Driven Design)** | A software design approach that centers the model on the core business domain |
| **Encryption at Rest** | Protection of stored data through encryption |
| **Encryption in Transit** | Protection of data moving between systems through encryption (e.g., TLS) |
| **Event Choreography** | An integration pattern where services react to events without a central orchestrator |
| **Event-Oriented Architecture** | An architectural style where services communicate primarily through events |
| **Event Storming** | A collaborative workshop technique for exploring complex domains through domain events |
| **Eventual Consistency** | A consistency model where distributed nodes converge to the same state given sufficient time |
| **Feature Flags** | Runtime toggles that enable or disable functionality without redeployment |
| **GitOps** | An operational model where Git is the single source of truth for infrastructure and deployment configuration |
| **Hook** | A lightweight, event-driven automation component that executes at lifecycle events |
| **Idempotency** | The property of an operation that produces the same result regardless of how many times it is executed |
| **Immutable Events** | Events that cannot be modified after they have been published |
| **Infrastructure as Code (IaC)** | The practice of managing infrastructure through machine-readable configuration files |
| **LSP (Language Server Protocol)** | A protocol that provides language-aware code intelligence to editors and tools |
| **MCP (Model Context Protocol) Server** | A standardized integration boundary that provides controlled access to external systems |
| **Non-Repudiation** | The guarantee that a party cannot deny the authenticity of their actions |
| **OKRs (Objectives and Key Results)** | A goal-setting framework linking objectives to measurable key results |
| **Principle of Least Privilege** | The practice of granting only the minimum permissions required |
| **Progressive Delivery** | A deployment approach that gradually exposes new features to subsets of users |
| **Read Model** | In CQRS, the optimized data structure used to serve query operations |
| **Retry and Backoff** | A resilience pattern that retries failed operations with increasing delays |
| **Saga** | A sequence of local transactions across services, coordinated by messages, that replaces a distributed transaction; undone by Compensating Transactions |
| **Semantic Lock** | An application-level state marking a record as mid-Saga, the default countermeasure for a Saga's missing isolation |
| **Separation of Concerns** | A design principle that separates a program into sections with distinct responsibilities |
| **Skill** | A reusable, loadable unit of domain expertise — knowledge and guidance without reasoning |
| **SLI / SLO / SLA** | Service Level Indicator / Objective / Agreement — metrics and commitments for service reliability |
| **SOLID** | Five object-oriented design principles: Single Responsibility, Open/Closed, Liskov Substitution, Interface Segregation, Dependency Inversion |
| **Subdomain** | A part of the overall business domain with its own bounded model |
| **TDD (Test-Driven Development)** | A methodology that writes tests before implementation code |
| **Transactional Outbox** | A pattern for reliably publishing domain events alongside database writes |
| **Ubiquitous Language** | A shared, precise vocabulary used consistently by all stakeholders and in all artifacts within a Bounded Context |
| **User Story Mapping** | A product planning technique that organizes user stories by user journey |
| **Value Stream Mapping** | A lean technique for analyzing the flow of materials and information required to bring a product to the customer |
| **Write Model** | In CQRS, the model responsible for handling commands and enforcing business rules |
| **Zero Trust Architecture** | A security model that requires verification of every request regardless of network location |

---

## References

### Internal References

| Reference | Location |
|---|---|
| Always-On Standards | `CLAUDE.md` |
| Factory Memory / Session State | `sdlc-context.json` |
| Plugin Manifest | `.claude-plugin/plugin.json` |
| Canonical Glossary | `skills/glossary-management/references/ubiquitous-language.md` |
| Methodology Review Criteria | `skills/methodology-review/` |
| Hook Registry | `hooks/hooks.json` |
| Schemas | `schemas/sdlc-config.schema.json`, `schemas/sdlc-manifest.schema.json` |
| MCP Configuration | `.mcp.json` *(deferred)* |
| LSP Configuration | `.lsp.json` *(deferred)* |

### Standards Referenced in Source Document

- Domain-Driven Design — Eric Evans, *Domain-Driven Design: Tackling Complexity in the Heart of Software*
- Event Storming — Alberto Brandolini
- Behavior-Driven Development — Dan North
- Test-Driven Development — Kent Beck
- SOLID Principles — Robert C. Martin
- Consumer-Driven Contracts — Martin Fowler / Ian Robinson
- The Test Pyramid — Martin Fowler
- GitOps — Weaveworks
- OpenAPI Specification — OpenAPI Initiative

### Related Standards

- [agentskills.io/skill-creation/best-practices](https://agentskills.io/skill-creation/best-practices) — Skill authoring best practices referenced in source document

---

*SDLC Artifact Factory — README v0.1.0 — Author: Shafi Babar*
