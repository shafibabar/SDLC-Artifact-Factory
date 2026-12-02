# Cold start: Fresh-Eyes Wave 3 (testing), at close-out 2026-12-02

All 24 testing skills are rebuilt and merged into branch `fresh-eyes/wave-3-testing`. The close-out (#1503, PR #1532, merged into the wave branch 2026-12-02) applied every cross-skill follow-up and re-ran the evals; the PR from the wave branch to `main` is with the product owner for review. Follow-ups: #1533, #1534. **No Wave 3 work is on `main` until the wave branch is merged.**

## Where the work is

| What | Where |
|---|---|
| Parent issue (decisions, check-ins, follow-ups in its comments) | #1450 |
| All finished Wave 3 work | branch `fresh-eyes/wave-3-testing` |
| Decisions (authoritative, with every follow-up) | `.sdlc-memory/tree/self/decisions/D048.md` on that branch |
| Audit findings | `discovery/fresh-eyes/wave-3-findings.md` and `wave-3/` on that branch |
| Finished rebuild: `go-contract-test` | #1489, PR #1506, merged into the wave branch. The research notes from its interrupted first attempt are kept in `discovery/fresh-eyes/handoff/go-contract-test-notes.md`; its sections 11 and 12 are superseded by the decisions of 2026-11-28 in D048. |
| Per-skill record (eval runs, diagnoses, grader changes) | comments on each sub-issue |
| Original campaign plan (was only on the old machine) | `discovery/fresh-eyes/handoff/fresh-eyes-plan.md` |
| Project-board tooling state (normally gitignored) | `discovery/fresh-eyes/handoff/github-project-state.json` |

## Status

- **Done:** 24 skills rebuilt (sub-issues #1456 to #1502 and follow-ups #1507, #1510, #1512, #1514, #1518); close-out batches 1 to 4 (test-pyramid, pipelines and deployment, chaos/makefiles/config/performance/NFR/SLO/Python build skills, WCAG 2.2 and the small fixes); catalog and gate green.
- **Eval re-runs after the close-out edits (#1503):** pass: bdd-feature-file, go-chaos-test, go-e2e-test, go-unit-test, mock-generation, nfr-specification, python-chaos-test, python-contract-test, python-e2e-test, python-load-test, react-e2e-testing, uat-plan.
- **Decided 2026-12-02 (option A for both) and logged as follow-ups under #1450:** #1533 `python-unit-test` (new, harder frozen cases) and #1534 `test-pyramid` (trim the brittle case `lean-plotkeeper-skip-the-heavy-testing` to five criteria). Both are merged as they are, with the facts below:
  - `python-unit-test`: all cases pass but the mean delta is about 0. The no-plugin arm answers two cases correctly because the prompts name each misconception. It needs new, harder cases, not a skill change.
  - `test-pyramid`: `lean-plotkeeper-skip-the-heavy-testing` still fails (0 of 3) after skill 3.2.2 and three grader fixes; the other two cases pass. Seven all-or-nothing criteria make it brittle.
- **Grader changes after freeze** (each logged on #1503): go-unit-test criterion 2, mock-generation criterion 5, three test-pyramid criteria and one more (all: the approved test-support class, or gobco used strictly, per D048).
- **Deferred by decision:** circuit breaker, bulkhead and retry in the Go and Python build skills; front-end performance, load and chaos testing (later wave); new pipeline jobs and make targets (with the pipeline skills' rebuild); the agent pass after `main`; the #1477 Python build-skill leftovers; go-e2e ports reaching Helm values; TypeScript 7.

## Next steps

1. Work #1533 and #1534 (each is self-contained: scope, budget, context to read).
2. The PR `fresh-eyes/wave-3-testing` to `main` is open for the product owner's review; it is never auto-merged.
3. After `main`: the agent pass, then the Fresh-Eyes synthesis decides whether the paused Architecture Review campaign continues.

## How the work is run (product owner's working preferences)

- The product owner is a product manager, not a programmer: plain language, decisions as short tables with a recommendation, and the agent runs all commands.
- Auto mode with approvals: proceed on approved plans; ask only for decisions that are theirs. Never claim an approval that was not given.
- Subagents do the heavy work, one at a time. Rebuild writer and eval author are separate subagents; a third, which never reads the skill, grades failing replies.
- CLAUDE.md § Work Record: detailed issue comment after each step (every eval run included), short commit messages, real PR body with "Eval changes after freeze".
- Check the eval verdict yourself before `exec_complete.py`; it merges with no review gate.
- Eval budget up to $7 per run; $450 ceiling for the wave. Stop and show the position if a skill keeps failing.
- A run hit by a usage limit is invalid, not a failure: check per-attempt errors before judging a result, then re-run after the reset.
- A frozen grader changes only when shown wrong (verify, original author makes the smallest edit, log it).

## Added on `main` the day of the move (#1508)

- `tests/run-skill-evals.sh` now posts each eval run to the issue named by the `issue-<number>-…` branch (`scripts/record-eval-run.py`). Check it appeared, then add the diagnosis comment; a subagent that runs evals passes `--run-by subagent`. See CLAUDE.md § Work Record for the exact bold lead-ins a tool reads.
- The `**Claude prompt**` and `**Interruption**` comments come from a **user-level** hook, which is not in this repository: set it up on the new machine if wanted.

## Lessons that cut eval re-runs

- Replies fail mostly because a rule is followed but not **said**. Each rebuilt skill has "What every answer states".
- Long replies hurt: tell the skill to answer as briefly as asked.
- Tell eval authors: at most 5 criteria per case, each raised by the prompt, no required mechanism where several work.
- Docker work: remove containers with `docker rm -v`, touch nothing the agent did not create.
