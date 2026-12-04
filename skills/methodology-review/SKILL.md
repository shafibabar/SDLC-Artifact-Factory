---
name: methodology-review
description: >
  Provides the review criteria and compliance checklist for the five non-negotiable
  methodologies: DDD, Event Storming, TDD, BDD, and SOLID. Used by the
  methodology-review hook on every artifact write and by any agent performing a self-review
  before submitting an artifact for phase gate validation. Defines what constitutes
  a pass, a warning, and a defect for each methodology in each phase.
version: 1.3.1
phase: cross-cutting
owner: factory-governance
created: 2026-06-24
tags: [ddd, tdd, bdd, solid, event-storming, governance, compliance, cross-cutting]
produces: methodology-compliance-report
domain: governance
status: stable
---

# Methodology Review

## Purpose

Every artifact this plugin produces is reviewed against the five non-negotiable methodologies before it can pass a phase gate. This skill is the review index: each check restates, briefly, a rule a domain skill already holds and names that skill (**Held in**). The substance lives there; nothing here adds a rule. It is used by:

- The methodology review hook: a `type: "agent"` PostToolUse hook in `hooks/hooks.json` that loads this skill on every Write or Edit under `artifacts/` and blocks on any defect. It judges from the artifact's own text only, so every criterion it applies is in this file.
- Any agent performing a pre-submission self-review, and the user reviewing an artifact before approval.

A **defect** is a check that applies to this artifact (its **Judged on** column names the artifact type, level or phase) and fails. A check on another artifact type, or one that needs other files or a run, is not judged by the hook: it is for self-review. A **warning** is worth noting but never blocks. Only what a check states is a defect: never block on a rule improvised from a check's wording.

### Which artifact is it?

Take the type from the frontmatter `name` or the path under `artifacts/<product>/`:

| Path | Type | Methodologies judged |
|---|---|---|
| `design/event-storming/big-picture.md`, `process-*.md`, `design-level.md` | Event Storming board at that level | Event Storming; DDD (language, event names; Aggregates at Software Design) |
| `design/*/aggregates.md`, `design/domain-model.md` (lean) | Aggregate design / domain model | DDD |
| `design/context-map.md` | Context Map | DDD |
| `design/architecture/cqrs-decisions.md`, `design/*/read-models.md` | Read-side decision / Read Models | DDD |
| `design/*/domain-event-catalog.md`, `design/*/ubiquitous-language.md` | Event catalog / language document | DDD |
| `ideate/acceptance-criteria/US-n.md` | Acceptance criteria | BDD |
| `implement/features/US-n.feature` | Feature file | BDD |
| Go, Python or TypeScript code and tests; test strategy and test reports | Implementation | TDD, SOLID |

---

## Domain-Driven Design (DDD)

### Applies to
Design artifacts that name domain concepts, and domain code in Implement. Each check runs only on the artifact types in its **Judged on** column.

### Required checks

| Check | Judged on | Pass | Defect | Held in |
|---|---|---|---|---|
| Ubiquitous Language | Any artifact | One word per concept within a context; plugin terms in their canonical form (`glossary-management`); product terms per the product's `design/<context>/ubiquitous-language.md` (D047-9) | Two words used for one concept in one context, not listed as candidate synonyms or an open question. Drift against the glossary is warned by the `terminology-drift-detector` hook, not blocked here | `ubiquitous-language` § 2, § 3, § 6 |
| Domain Event names | Any artifact that names Domain Events | Past-tense business facts in the context's language (`PreorderPlaced`, `RefundIssued`) | An event named as a state, a command or a technical action (`OrderReady`, `PlaceOrder`, `RowInserted`) | `domain-event-catalog` § 2; `event-storming-facilitation` § Purpose |
| Aggregate boundaries | Aggregate design, domain model, Software Design board | Each Aggregate states the true invariant it holds; other Aggregates referenced by ID only; one use case changes one Aggregate instance; consequences elsewhere travel as Domain Events. A use case with no rule across records may be a Transaction Script or Active Record | An Aggregate with no invariant; one transaction changing two Aggregates; an object reference between Aggregates; code in a design artifact (D047-10) | `aggregate-design` § 1–3, § 5 |
| Context definitions | Context Map | Every context cites the evidence for its boundary, or is marked *assumed* with an open question | A context with no cited evidence | `bounded-context-mapping` § 1, § 4 |
| Context Map relationships | Context Map | Every line marks its upstream side and carries one relationship pattern with a reason naming a pattern considered and rejected | A line with no pattern, no upstream side, or no reason | `bounded-context-mapping` § 5; `context-map-patterns` |
| Data ownership | Context Map; container diagram | Every record is written by one context (one write authority) | Two contexts write the same record | `bounded-context-mapping` § 6; `container-diagram` |
| Read side (CQRS) | Read-side decision; Read Models | Each context on the ladder's rung 1 unless a named trigger with evidence; every projected view states its staleness as a figure with a reason and its read-your-writes method; Read Models apply the decided rung, never re-decide it; no rule checks a Read Model. Lean: no decision record, Read Models listed in `domain-model.md` | A projection with no named trigger; a projected view with no staleness figure; a rule guarded by a Read Model | `cqrs-pattern` § 1–4 (D047-4); `read-model-design` § 1, § 3 |

### Review procedure
1. Identify the artifact type (table above) and run only the checks judged on it.
2. Check every domain term and every Domain Event name in the artifact.
3. Self-review only (needs other files): terms against the product's language documents; the Context Map covers every inter-context relationship the artifact references.

---

## Event Storming

### Applies to
Design. Every profile runs a **Big Picture** of the whole product; at lean it is the only level, and subdomains are classified afterwards from it (D047-14, `subdomain-distillation`). Standard and enterprise also run **Software Design** (required) and **Process Modelling** (optional, for the processes the hotspot vote picks). The level is the frontmatter `name` (`event-storming-big-picture`, `event-storming-process-<slug>`, `event-storming-design-level`) or the file name. Run the all-levels checks, then only the checks for that level. Held in `event-storming-facilitation` unless stated.

### Required checks: every level

| Check | Pass | Defect |
|---|---|---|
| Domain Events | Past-tense business facts on a timeline in time order (§ Purpose, § 3, Anti-Patterns) | Technical events, or events sorted by entity instead of time |
| Every card sourced | Each card cites its source artifact, or is labelled *assumed*. An *assumed* card needs only that label, not a hotspot of its own (§ 1) | A card with neither a source nor the *assumed* label |
| Hotspots captured | Each hotspot is a question for the product owner with the assumption used meanwhile; none marked resolved without an answer (§ 1, § 6) | A hotspot with no question or no assumption; one marked resolved by the agent. An empty hotspot list is a warning |
| Agent-run honesty | An agent-run board lists its inputs in `traces-to` and says it is a hypothesis (§ 1) | An agent-run board presented as an agreed workshop outcome |

### Required checks: Big Picture

| Check | Pass | Defect |
|---|---|---|
| Pivotal events and swimlanes | At least one pivotal event marked; swimlanes where flows run in parallel (§ 3) | No pivotal event |
| Bounded Context candidates | Candidates, each with its evidence (pivotal event, swimlane, actor change, a word whose meaning shifts), at every profile, lean included. Candidates are hints; `bounded-context-mapping` decides them (§ 3) | No candidates, or a candidate with no evidence. Never a defect: boundaries not drawn or decided |
| No Aggregates | No Aggregates under any name: no consistency units, no table of invariants per area (§ 3, § 7) | Any Aggregate or disguised Aggregate |

Commands, Policies and Read Models are not on a Big Picture (§ 7): their absence is never a defect, and neither is an event without a Command.

### Required checks: Process Modelling

| Check | Pass | Defect |
|---|---|---|
| The chain | Actor → read model → command → system → event → policy; every path reaches a stated stable end; policies read "whenever [event], then [command]" (§ 4) | A path with no stable end; a policy not in whenever/then form |
| Breaks are hotspots | An event with no cause, or a command with no actor and no policy, is recorded as a hotspot. An event produced by an external system needs no command (§ 4) | A break filled with an invented command or policy |
| No Aggregates | Aggregates are left to Software Design (§ 7) | Aggregates named |

### Required checks: Software Design

| Check | Pass | Defect |
|---|---|---|
| Aggregates | Each Aggregate (consistency unit) states the invariant that must hold at every instant (§ 5; `aggregate-design` § 2) | An Aggregate with no invariant |
| Contexts confirmed by language | Each Bounded Context candidate states the language change that justifies it (§ 5) | A candidate with no language change; contexts drawn one per Aggregate |

### Review procedure
1. Find the level; run the all-levels table, then that level's table only.
2. Self-review only: no architecture artifact exists before the Big Picture (§ Purpose); Software Design runs only on a modelled process (§ 2); run `event-storming-facilitation`'s validator.

---

## Test-Driven Development (TDD)

### Applies to
Implementation code in Go, Python and TypeScript, its tests, and the test strategy and test reports. Implementation code is not written under `artifacts/`, so the hook judges only the coverage check on strategy and report artifacts; the rest is self-review.

### Required checks

| Check | Judged on | Pass | Defect | Held in |
|---|---|---|---|---|
| Test file exists | Implementation file | A matching test file exists (or the file is in the gate's narrow exemptions). The `tdd-gate` hook checks only that the file exists and holds a test, never timestamps, commits or order (D048-1) | No matching test file | `scripts/tdd-gate.sh` header |
| Test first | Practice, not judged from history | Red, Green, Refactor: a failing test seen to fail for the expected reason, then the least code | Never inferred from commit order | `go-unit-test`, `python-unit-test` U1 |
| Behaviour through the public surface | Test files | Tests assert observable behaviour, never private fields or call counts on the product's own code | A test asserting internal state | `go-unit-test`, `python-unit-test` U2 |
| Behaviour names and tables | Test files | Tests named for the behaviour; Go cases in a table, Python rows in a named `parametrize` | Near-identical test functions instead of a table; unnamed rows | `go-unit-test` checklist; `python-unit-test` test-shape reference |
| Coverage | Test strategy; test report | 100% of lines and of branches, judged separately (Go: statement blocks plus `gobco` branches). Only machine-generated code and the approved test-support class excluded automatically; any other exclusion listed for the product owner's approval. A result above 90% and under 100% passes only with the product owner's recorded waiver | A lower target stated; a gate reported met below 100% with no recorded waiver; a waiver at 90% or below; an unlisted exclusion | `test-pyramid` § Policy 3–4 (D048 A); `go-unit-test` U5–U7; `python-unit-test` U5–U7; `react-component-testing` C6 |

### Review procedure
1. For each implementation file, confirm a matching test file exists.
2. Read a sample of tests for behaviour names and public-surface assertions.
3. In a strategy or report, check the coverage figures, exclusions and waivers against the Coverage row.

---

## Behavior-Driven Development (BDD)

### Applies to
Acceptance criteria (Ideate) and feature files (Implement, Quality), judged separately. Every product size, lean included.

### Required checks: acceptance criteria (`ideate/acceptance-criteria/US-n.md`, held in `acceptance-criteria`)

| Check | Pass | Defect |
|---|---|---|
| Example map cited | Cites `ideate/example-maps/US-n.md` | No map cited |
| IDs | Every criterion `AC-US-n.m` | Another ID scheme |
| Three angles | At least one happy, one negative and one edge criterion | An angle missing |
| Form | Given/When/Then, or Rule/Verify/Example where there is no action flow; observable pass or fail in business language, one action each | A criterion with no observable outcome; a quality target written as a criterion instead of cited by NFR ID |

### Required checks: feature files (`implement/features/US-n.feature`, held in `bdd-feature-file`)

| Check | Pass | Defect |
|---|---|---|
| Traceable | One file per story, `US-n.feature`; every scenario tagged `@AC-US-n.m` plus one of `@happy`, `@negative`, `@edge`; all three angles present | An untagged scenario; another ID scheme; an angle missing |
| Rules | One `Rule:` per example-map rule | Scenarios not grouped under the map's rules |
| Declarative | The product's terms, one `When`, an observable `Then`; clicks, requests and queries live in step definitions | UI or API steps in a scenario |
| No invented behaviour | Values, limits, actors and outcomes as in the criteria | A scenario with no matching criterion |

### Review procedure
1. Judge the artifact against its own table only.
2. Self-review only: every Must Have criterion has a scenario (`bdd-feature-file`'s validator with `--must`); step definitions exist and run strict, with undefined, pending or zero scenarios failing the run. Runners: godog (Go), pytest-bdd (Python, D048).

---

## SOLID

### Applies to
All generated code in Implement: Go backend, Python backend and React + TypeScript frontend. Self-review only (code is not written under `artifacts/`).

| Principle | Pass | Defect |
|---|---|---|
| **S** Single Responsibility | Each struct, class, function or component has one reason to change | A handler that validates, writes to the database, sends email and formats the response |
| **O** Open/Closed | New behaviour added through new types, functions or components | A new case added by editing an existing `if`/`switch` chain |
| **L** Liskov Substitution | Every implementation honours its interface or Protocol in full | A read-only repository that panics or raises on `Save` |
| **I** Interface Segregation | Small, consumer-defined interfaces or Protocols | One wide interface whose consumers each use two methods |
| **D** Dependency Inversion | Business logic depends on abstractions; concrete adapters are wired in the composition root | A service that constructs its own database adapter |

### Review procedure (Go — `go-project-structure`)
1. Dependencies point inward; interfaces are declared by the consuming package, not the providing one.
2. Each struct has one named responsibility; no constructors of concrete adapters inside business logic; wiring lives in `cmd/`.

### Review procedure (Python — `python-project-structure`, `python-repository-pattern`)
1. Ports are `typing.Protocol` classes declared in `domain` or `service_layer`; adapters match their shape without importing or inheriting them.
2. Dependencies point inward; the composition root only wires and makes no business decision; the static type check runs in CI.

### Review procedure (React + TypeScript — `react-component-design`)
1. Each component is one well-named visual responsibility; fetching, derived state and effects live in custom hooks, presentation in presentational components.
2. Components depend on props, not concrete service implementations; new behaviour arrives as new components or hooks.

---

## Applying This Skill

1. Identify the artifact type, phase and (for Event Storming) level.
2. Run each applicable methodology's checks judged on that type.
3. Record every defect with: artifact, methodology, violated check, remediation.
4. Zero defects: pass. One or more: fail, returned to the producing agent for remediation and re-submission.
5. Warnings are recorded in the artifact's frontmatter and never block the gate.

See `./references/review-report-template.md` for the standard output format of a methodology review result.
