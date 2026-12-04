# Fresh-Eyes Discovery (started 2026-10-11)

A whole-repo traversal to find refactor ideas. It looks at the components **as they actually are**, not through CLAUDE.md / README.md / the Architecture Review charter. There are four lenses: **skill/agent depth, real-world usage, maintainability, portability**.

- **Approved by Shafi:** 2026-10-11 (plan mode). The approval covers **discovery only**. Every change outside `discovery/` needs a separate "go" after Shafi reviews the backlog.
- **Architecture Review campaign:** closing (D050, 2026-12-04): finish the four remaining agents (#1570), then close it; P6 to P9 are dropped.
- **Branch:** notes live on `main` under `discovery/fresh-eyes/` (merged 2026-10-12; the `discovery/fresh-eyes` branch is retired). Each later pass runs on a short-lived branch off `main`.
- **Execution:** one subagent at a time (parallel runs hit Shafi's session limits). Each pass writes its file before the next starts.

## Cold-start / resume

Where the work is now: [HANDOFF.md](HANDOFF.md). All discovery passes are finished (the table below); the synthesis is decided (D050).

## Rules for every pass

**Fresh-eyes rule:**
- Read the component files first.
- Treat CLAUDE.md and the charter as *current rules to challenge*, not constraints. A proposal that breaks a rule names the rule it breaks.
- Every finding cites `file:line` evidence.
- No edits outside `discovery/`.

**Findings format.** Each pass file starts with a short narrative, followed by:

| ID | Lens | Evidence (file:line) | Observation | Proposal | Kind | Impact H/M/L | Effort S/M/L | Confidence |
|---|---|---|---|---|---|---|---|---|

- IDs are `P<pass>-<n>`, e.g. `P04-07`.
- `Kind` is one of: new-skill · new-reference · new-asset · new-script · new-test · description-rewrite · agent-change · command/hook-change · merge/delete · process · docs · portability · bug.

## Passes

| # | Pass | Lens | Status | File |
|---|---|---|---|---|
| 00 | Baseline health | all | done | [00-baseline.md](00-baseline.md) |
| 01 | Dogfood run (`--plugin-dir`, sample product) | usage | partial — Strategy done, paused at Ideate step 1 of 11; defects filed as #1247–#1258 | [01-dogfood.md](01-dogfood.md) |
| 02–08 | Skills by domain | depth | superseded — each Phase C wave writes its own findings file | — |
| 09 | Agents + commands + hooks + repo-root scripts + schemas | depth/usage | done (2026-12-03) | [09-agents-commands-hooks.md](09-agents-commands-hooks.md) |
| 10 | Maintainability | maintainability | done (2026-12-03) | [10-maintainability.md](10-maintainability.md) |
| 11 | Portability | portability | done (2026-12-03) | [11-portability.md](11-portability.md) |
| 12 | Synthesis: ranked backlog + P5–P9 re-plan | all | done (2026-12-03), decided 2026-12-04 (D050) | [12-synthesis.md](12-synthesis.md) |
| 13 | Proposal: product state and approvals (#1251, #1253) | usage | approved 2026-10-12 (all recommendations); built, merged #1284 | [13-proposal-product-state.md](13-proposal-product-state.md) |
| 14 | Proposal: scale output to the product (#1257) | usage | approved 2026-10-12 (all recommendations); built | [14-proposal-output-scaling.md](14-proposal-output-scaling.md) |

## Refactor campaign progress (scope expanded 2026-10-11: discover + augment)

Phases A and B, Waves 1 to 3 and the agent pass (#1539) are merged. Skill waves 4 to 9 are parked (D050). The original plan is in [handoff/fresh-eyes-plan.md](handoff/fresh-eyes-plan.md).

| Phase | Parent | Status |
|---|---|---|
| A — folder spec, `sources:`, layout linter, evals runner, migration script, standard rewrite | #1224 | **done** — merged to main via #1237 (851ac0a), CI green |
| B — pilot: vision-statement, adr-authoring, go-repository-pattern | #1238 | **done** — approved by Shafi, merged to main via #1245 (35a903f) |
| C — domain waves (per-skill issues) | — | **started 2026-10-19** (Shafi's go; depth/eval budget/Go compile check decided 2026-10-12) |
| C / Wave 1 — strategy + discovery + validation (21 skills + 2 new) | #1292 | **done** — merged to main via #1375 (53af4ce). Findings: [wave-1-findings.md](wave-1-findings.md) (50); 15 research files; decisions D045, D046; 23 skills rebuilt (PRs #1351–#1374), all clean on structure, layout and evals |
| C / Wave 2 — domain-modeling + architecture (24 skills + 1 new) | #1376 | **done** — merged to main via #1448 (d845109); 25 skills rebuilt (#1387–#1411, #1423), 7 research files, pipeline D047. Findings: [wave-2-findings.md](wave-2-findings.md). Follow-up #1438 merged via #1449 (918b31f) |
| C / Wave 3 — testing (24 skills) | #1450 | **merged to `main` 2026-12-03 (PR #1535)** — decisions D048; all 24 skills rebuilt; eval follow-ups #1533 (python-unit-test) and #1534 (test-pyramid) done. Findings: [wave-3-findings.md](wave-3-findings.md) |
| Agent pass (13 agents) | #1539 | **merged to `main` 2026-12-03 (PR #1555)** — decisions D049; out-of-date lines fixed (#1540); test-strategist, requirements-analyst, enterprise-architect and domain-modeler at the P5 standard with passing acceptance tests (#1541–#1544); 9 of 13 agents done. Findings: [agent-pass-findings.md](agent-pass-findings.md). Follow-ups #1552–#1554 |
| C / Waves 4 to 9 — the remaining skills | — | parked (D050) |
| Synthesis follow-through | #1566 | **in progress** — #1567 and #1568 merged into `fresh-eyes/follow-through`; #1569 in PR #1573; #1570 next |

Phase A facts a resuming session needs:
- Evals live at ROOT `evals/<skill>/<case>/` — `claude plugin eval` refuses dirs inside `skills/`.
- `tests/run-skill-evals.sh <skill>` passes only if all cases pass AND mean delta > 0. Cost ref: 3 cases × 3 runs × 2 arms ≈ $4.50–7; budget up to $7 per run (raised from ~$2/skill on 2026-10-30), the default cap; re-runs after a fix are fine.
- Evals are written by a fresh subagent, not the rewriting session, and frozen in a `Freeze evals: <skill>` commit before the first run; a grader changed after that is logged in the PR (added 2026-10-30 on the user's go; applies from #1346 on). Brief: `skills/skill-authoring-standards/templates/eval-author-brief.md`.
- Skill pointers start with `./`. A bare `templates/` or `scripts/` may be a product path (Helm) or repo-root scripts.
- Layout: every skill is clean, and the linter and `validate-skill-structure.sh --all` block in the gate (since #1569).
- Plan tooling runs from the main-tracking worktree, with `.state.json` symlinked to the primary checkout's.

## Side-task: required `summary` (DONE — merged to main in dc5d07f)

Make artifact frontmatter `summary` REQUIRED everywhere, then merge to main. Findings so far:
- Consumer: `scripts/memory/ingest.py` `build_texts()` uses `summary` verbatim as the L0 abstract (falls back to first paragraph, ~140 chars). Form it as ONE sentence, ≤ ~200 chars, placed after `created:`.
- 105 artifact-frontmatter templates in 89 skill files: 42 in SKILL.md, 45 in references/, 1 in assets/. Detect them with `_scan_frontmatter_block` in `scripts/lint-duplication.py` (name-first block with ≥3 of version/phase/owner/created). Shapes vary, e.g. vision-statement's has no `owner`.
- Also: the 10 `skills/*/scripts/scaffold-*.sh` (emit frontmatter) and `validate-*.sh` (check fields), with their tests in `tests/scripts/`. `scripts/validate-artifact-structure.sh` REQUIRED gets `summary` again, and its test fixture changes. Add `summary` to `ARTIFACT_FM_MANDATED_KEYS` in `lint-duplication.py`. Update CLAUDE.md § Artifact Standards (6 fields), README, `skills/memory-recall` (required again), and the `schemas/sdlc-manifest` check if relevant.
- Then: version bumps (MINOR), rebuild the catalog, `scripts/lint-all.sh`, `tests/run-smoke-tests.sh scripts schemas arch`, CHANGELOG, push main.
- Work in a separate worktree off `main` (the `discovery/fresh-eyes` branch is retired).

## Dogfood defects filed (2026-10-12)

Pass 01's defects, re-verified against `main` and filed as issues (label `discovery`):

| Issue | Defect |
|---|---|
| #1247 | Phase gate never fires for installed users (namespaced agent names) |
| #1248 | Owner's name hard-coded into agents/skills, leaks into product artifacts |
| #1249 | Decisions and open questions never indexed by the memory engine |
| #1250 | Commands/agents can't locate plugin files (no `CLAUDE_PLUGIN_ROOT`) |
| #1251 | Product vs plugin state confusion (`sdlc-context.json`, `/sdlc-status`) |
| #1252 | `_manifest.json` from the hook fails the plugin's own schema |
| #1253 | Approval state never persisted |
| #1254 | Agents without Bash can't follow memory-recall or run validators — **fixed 2026-10-18**: `tools:` is an allow-list; engineers had Bash only, ux-architect nothing; all 13 now get the standard set and preload `memory-recall` |
| #1255 | `type: "agent"` PostToolUse hooks show no evidence of running — **fixed 2026-10-18**: they ran, but the methodology hook's Read of its skill was denied and it passed everything; now loads the skill via the Skill tool and fails closed; acceptance-test hook removed |
| #1256 | product-strategist writes requirements-analyst's artifacts |
| #1257 | Phase output not scaled to product size (enhancement) |
| #1258 | Memory engine first-run issues |
