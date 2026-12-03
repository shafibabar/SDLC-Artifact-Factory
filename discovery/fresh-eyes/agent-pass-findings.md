# Agent pass — findings (2026-12-03)

Read-only audit of all 13 agents, the commands and `tests/agents/` after Wave 3 merged to `main`. Parent #1539, decisions D049. Line numbers are as of `main` at `060b4ef`.

**What was checked:**
- every path-like reference in `agents/*.md`, `commands/*.md` and `tests/agents/*.sh`, against the filesystem;
- every agent artifact path, against `skills/artifact-manifest/resources/phase-requirements.json`;
- all 13 agents, for D048 and Wave 1–3 rules;
- 22 directive citations, spot-checked against the content of the cited skill.

**Result:**
- no broken paths, no missing skills, every cited validator exists;
- all 22 spot-checked citations are backed by the cited skill;
- all 13 agents meet the hard CLAUDE.md rules (cross-cutting skills, exact `tools:`, owns / does-not-own).

## State per agent

| Agent | Version | Lines | Manifest fields | Directives | Acceptance test | Out-of-date (H/M/L) |
|---|---|---|---|---|---|---|
| backend-engineer | 2.9.0 | 402 | yes | yes | yes | 0/1/1 |
| data-architect | 2.4.1 | 377 | yes | yes | yes | 0/1/0 |
| data-engineer | 1.3.0 | 173 | no | no | no | 0/1/1 |
| domain-modeler | 1.9.0 | 300 | no | no | yes | 0/0/0 |
| enterprise-architect | 1.10.8 | 285 | no | no | no | 0/0/2 |
| frontend-engineer | 3.6.0 | 433 | yes | yes | yes | 0/0/2 |
| platform-engineer | 2.5.0 | 424 | yes | yes | yes | 0/1/0 (deferred, D049.3) |
| product-strategist | 3.10.0 | 276 | yes | yes | yes | 0/0/0 |
| requirements-analyst | 1.13.0 | 370 | no | no | no | 0/0/0 |
| security-architect | 1.4.0 | 177 | no | no | no | 0/0/0 |
| security-engineer | 1.4.1 | 215 | no | no | no | 0/1/0 |
| test-strategist | 2.6.0 | 255 | no | yes | no | 0/1/2 |
| ux-architect | 2.5.0 | 257 | no | no | no | 0/0/1 |

## Out-of-date lines (#1540)

### test-strategist
- **M, L138:** says flaky tests are "tagged non-blocking quarantine with a deadline". `skills/test-pyramid/references/flaky-and-suite-selection.md:37` and D048 (end-to-end) say they are named in the quarantine list file, not tagged or skipped.
- **L, L142:** says "WCAG 2.2" without **AA** (D048).
- **L, L152:** "mutation periodically, not per-PR" leaves out that the release run blocks (`skills/go-mutation-test/SKILL.md:81`). L191 states it correctly.

### backend-engineer
- **M, L155–161:** on a Python stack it loads only the Python unit and integration test skills. No agent loads the 20 Python build skills. Fix per D049.2: load them on demand.
- **L, L172:** says data-engineer claims the Python `dockerfile`. data-engineer has no `python-dockerfile` skill and no `produces:`.

### data-architect
- **M, L369:** the checklist says every event has a "registered" schema and a `BACKWARD` compatibility mode. `skills/event-schema-design/SKILL.md` §3 (about L72–73) has no registry at lean and chooses the mode case by case. Its own directive (L183–186) is correct.

### data-engineer
- **M:** it writes Go stage workers test-first (L26, L147, L169) but loads no test skill. It also says nothing about the D048 coverage and mutation rules.

### security-engineer
- **M, L120:** says the `tdd-gate` hook verifies test files "precede" implementation. The hook checks only that a test file exists.

### frontend-engineer
- **L, L134 and L154:** assign performance, load and chaos testing to test-strategist. D048 places the front-end versions in the React skills, and they are deferred.
- **L, Directive 8 and checklist (L396–426):** never state React's 100% lines and branches or "every mutant caught or recorded".

### enterprise-architect
- **L, L201–206:** the example ADRs come from the first product. "Use Apache AGE" is already the default. "Graph Service" and "Classification Service" are that product's services. "/v1/ versioning" is already `api-contract-design`'s default, so it needs no ADR.

### ux-architect
- **L, L68:** says "Acceptance criteria (Gherkin)". Rule format is also allowed.

### Commands
- **M, `commands/sdlc-quality.md:12`:**
  - "periodic mutation testing on critical packages" is wrong: D048 puts all product code in scope, and the release run blocks;
  - "performance baselines" is out of date: D048 compares old and new code side by side;
  - React browser end-to-end tests are not invoked.
- **L, `commands/sdlc-implement.md:12–13`:** says tdd-gate is enforced "once built" (it is built). "Test Pyramid targets" implies ratios, which test-pyramid does not set. It also says criteria are only "Gherkin".

### Records
- The `sdlc-context.json` record (`p5_progress`) and CLAUDE.md say 4 of 13 agents carry the P5 fields. data-architect was done on 2026-08-03 (`6ce0568`, `b8e36f3`), so the true count is 5.

## Ownership
- The 20 rebuilt test skills that no agent preloads are loaded on demand by test-strategist (L68–74) and backend-engineer (L153–161). This is by design (W3-D16).
- No agent lists these skills; none was rebuilt in a wave:
  - go-grpc-handler, go-amqp-*, go-mongodb-repository, document-data-modeling, conductor-workflow-authoring;
  - gitops-workflow, progressive-delivery, incident-management, dora-metrics;
  - risk-register, value-stream-map, miro-board-notation.
- Five skills are listed by two agents. Each is documented as "applied, not written", so none conflicts: user-persona, jtbd-analysis, impact-mapping, context-map-patterns, secrets-management.

## P5 standard: remaining agents
- **This pass (D049.1):**
  - test-strategist (M; has directives);
  - requirements-analyst (L; drives 17 rebuilt skills);
  - enterprise-architect (L; 13);
  - domain-modeler (M; has an acceptance test).
- **Left for the synthesis:** data-engineer, security-architect, security-engineer, ux-architect.

## Outcome (2026-12-03)
- **Done:** #1540 to #1544.
- **Agents at the P5 standard:** 9 of 13.
- **Acceptance tests:** all four new or kept tests pass at `SMOKE_TEST_TIMEOUT=300`. backend-engineer's own test needs that limit; it times out at the 90 s default.
- **Skill-level findings, moved to follow-ups:**
  - #1552: the methodology-review Event Storming checks contradict event-storming-facilitation.
  - #1553: artifact names out of step between `phase-requirements.json`, skills and the catalog.
  - #1554: the anti-corruption-layer rule conflict, the Python got/want rule, requirements-analyst's handoff preload, and the saga terms (Q004).
