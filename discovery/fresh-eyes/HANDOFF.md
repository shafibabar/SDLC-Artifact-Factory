# Cold start: Fresh-Eyes after Wave 3 and the agent pass, both merged to `main` (2026-12-03)

All 24 testing skills are rebuilt and on `main`. The close-out (#1503, PR #1532, merged into the wave branch 2026-12-02) applied every cross-skill follow-up and re-ran the evals; follow-ups #1533 and #1534 were done the same day. **The product owner approved the wave, and PR #1535 merged it to `main` on 2026-12-03** (merge commit `e4271a7`). All work branches, including `fresh-eyes/wave-3-testing` and `fresh-eyes/agent-pass`, were deleted locally and on GitHub on 2026-12-03 after checking that each was fully merged into `main`.

**Agent pass (2026-12-03, parent #1539, decisions D049):**
- All six sub-issues are done and on `main`:
  - #1540 fixed the out-of-date lines in 8 agents and 2 commands; backend-engineer now owns Python services.
  - #1541–#1544 brought test-strategist, requirements-analyst, enterprise-architect and domain-modeler to the P5 standard, each with an acceptance test that passes.
  - #1545 is the close-out.
- 9 of 13 agents now meet the standard. data-engineer, security-architect, security-engineer and ux-architect wait for the synthesis.
- The product owner approved it, and PR #1555 merged it to `main` on 2026-12-03 (merge commit `29c4acc`).
- Follow-ups found on the way: #1552 (methodology-review could fail a correct lean Event Storming Big Picture; **fixed on `main` by PR #1557, 2026-12-03**, `methodology-review` 1.3.0 aligned with D047/D048), #1553 (artifact names), #1554 (small skill inconsistencies; **fixed on `main` by PR #1559, 2026-12-03**).
- Findings: `discovery/fresh-eyes/agent-pass-findings.md`.

## Where the work is

| What | Where |
|---|---|
| Parent issue (decisions, check-ins, follow-ups in its comments) | #1450 |
| All finished Wave 3 work | `main` (PR #1535) |
| Decisions (authoritative, with every follow-up) | `.sdlc-memory/tree/self/decisions/D048.md` on that branch |
| Audit findings | `discovery/fresh-eyes/wave-3-findings.md` and `wave-3/` on that branch |
| Finished rebuild: `go-contract-test` | #1489, PR #1506, merged into the wave branch. The research notes from its interrupted first attempt are kept in `discovery/fresh-eyes/handoff/go-contract-test-notes.md`; its sections 11 and 12 are superseded by the decisions of 2026-11-28 in D048. |
| Per-skill record (eval runs, diagnoses, grader changes) | comments on each sub-issue |
| Original campaign plan (was only on the old machine) | `discovery/fresh-eyes/handoff/fresh-eyes-plan.md` |
| Project-board tooling state (normally gitignored) | `discovery/fresh-eyes/handoff/github-project-state.json` |

## Status

- **Done:** 24 skills rebuilt (sub-issues #1456 to #1502 and follow-ups #1507, #1510, #1512, #1514, #1518); close-out batches 1 to 4 (test-pyramid, pipelines and deployment, chaos/makefiles/config/performance/NFR/SLO/Python build skills, WCAG 2.2 and the small fixes); catalog and gate green.
- **Eval re-runs after the close-out edits (#1503):** pass: bdd-feature-file, go-chaos-test, go-e2e-test, go-unit-test, mock-generation, nfr-specification, python-chaos-test, python-contract-test, python-e2e-test, python-load-test, react-e2e-testing, uat-plan.
- **Follow-ups done 2026-12-02 (option A for both), merged into the wave branch:**
  - #1533 `python-unit-test` (PR #1536): two give-away cases replaced by harder ones written by a fresh subagent, frozen `e8b8abc`; evals pass 3/3, delta +0.89 (was about 0). Skill unchanged. Also fixed the eval runner on stock macOS (BSD `mktemp`).
  - #1534 `test-pyramid` (PR #1537): `lean-plotkeeper-skip-the-heavy-testing` trimmed from 7 to 5 criteria (logged grader change); skill 3.2.3 adds the full exclusion rule and front-end 100% to the lines every answer states; evals pass 3/3, delta +1.00.
- **Grader changes after freeze** (each logged on #1503): go-unit-test criterion 2, mock-generation criterion 5, three test-pyramid criteria and one more (all: the approved test-support class, or gobco used strictly, per D048).
- **Deferred by decision:** circuit breaker, bulkhead and retry in the Go and Python build skills; front-end performance, load and chaos testing (later wave); new pipeline jobs and make targets (with the pipeline skills' rebuild); the agent pass after `main`; the #1477 Python build-skill leftovers; go-e2e ports reaching Helm values; TypeScript 7.

## Next steps

1. The synthesis is decided (D050). **Now:** parent #1566, integration branch `fresh-eyes/follow-through`: #1567 records and licence, #1568 hook safety (synthesis package 1), #1569 accurate records (package 2), #1570 four agents and closing the Architecture Review. One pull request to `main` at the end, for the product owner.
2. Waiting: packages 3, 5, 6 and 7 of the synthesis; skill waves are parked.

## Moving to a new machine (2026-12-03)

- **Code:** everything is on `main` on GitHub. No other branch exists, locally or remotely.
- **Board tooling state:** it is gitignored, so restore it with `cp discovery/fresh-eyes/handoff/github-project-state.json scripts/github-project/.state.json`. The snapshot was refreshed on 2026-12-03 and has no active plan.
- **Memory engine:** `.sdlc-memory/` holds the search index. Its tree files are in git, but the `.venv` and index database are local; run `bash scripts/memory/bootstrap.sh` once to rebuild them. The old machine's install had failed, so search fell back to keyword matching.
- **Claude Code auto-memory:** the user-level memory folder (`~/.team-claude/projects/<this repo>/memory/`) is not in this repository. Copy it across to keep the working notes, or start fresh; the essentials are in this file and CLAUDE.md.
- **Sanity check:** run `bash scripts/lint-all.sh`; it should exit 0. It needs `python3` with `jsonschema` and `yaml`.
- **Work Timeline hook (optional):** the `**Claude prompt**` and `**Interruption**` comments on `issue-<n>-…` branches come from a user-level `UserPromptSubmit` hook, not from this repository. To keep it:
  1. Clone `shafibabar/work-timeline` to `~/PerShafi/work-timeline`.
  2. Add the hook to the user-level Claude Code settings (`~/.team-claude/settings.json` on the old laptop), so that it runs `~/PerShafi/work-timeline/hooks/log-prompt.py`.
  
  The page is at https://shafibabar.github.io/work-timeline/ and needs a classic GitHub token with `repo` and `read:project`. An empty `.work-timeline-off` file opts a repository out.

## How the work is run (product owner's working preferences)

- The product owner is a product manager, not a programmer: plain language, decisions as short tables with a recommendation, and the agent runs all commands.
- Auto mode with approvals: proceed on approved plans; ask only for decisions that are theirs. Never claim an approval that was not given.
- Subagents do the heavy work, one at a time. Rebuild writer and eval author are separate subagents; a third, which never reads the skill, grades failing replies.
- **Every skill rebuild starts with discovery** (the product owner's correction, 2026-11-28). The steps, in order:
  1. A subagent audits the skill as it is now and posts the discovery comment.
  2. A second subagent researches what the rebuild needs from `research/` and official docs. Skip it when existing research covers it, and say so on the issue.
  3. The rebuild writer works, then the main session verifies.
  4. A separate eval author writes the cases and the `Freeze evals:` commit is made.
  5. Eval runs, with diagnosis comments and an independent grader for failing replies.
  6. CI passes on Linux and macOS, a real PR body is written, and the PR is merged.
  
  A wave-level audit does not replace the per-skill discovery: decisions and neighbouring skills change between the two.
- **Lab rules** for any subagent that runs real tools (Docker, kind, Go, Python, Helm) on the product owner's laptop. They come from an incident on 2026-11-28 (#1495), when a subagent ran `docker builder prune -f` and cleared the machine's whole build cache. Put these lines in every lab brief:
  - Never run machine-wide cleanup (`docker builder prune`, `docker system prune`, `docker image prune -a`, `kind delete clusters --all`). Remove only the named objects the lab created (containers with `docker rm -v`).
  - Run Go only with `GOROOT`, `GOPATH`, `GOCACHE` and `GOBIN` inside the lab folder and `GOTELEMETRY=off`, never a bare `go` command. Keep kube and Helm state in the lab folder too (`--kubeconfig`, `KUBECACHEDIR`, `HELM_*_HOME`), and never create or change `~/.kube/config`. Install Python packages only into a venv in the lab folder.
  - After each lab, check Docker (`docker system df`, images, networks, volumes), `~/.kube` and `~/Library/Application Support/go` against their state before the lab, and report any difference to the product owner.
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
- **The eval judge never sees the prompt.** `claude plugin eval`'s judge (a small model by default) gets only the reply and the criteria. A criterion fails when its qualifier, such as the product size, the figure or the exception, sits only in the prompt or in another paragraph of the reply. Write each "What every answer states" sentence with every qualifier inside it. Diagnose a unanimous failure by giving the judge model only the criteria and the reply: `claude -p --model haiku`. The eval-author brief (`skills/skill-authoring-standards/templates/eval-author-brief.md`, items 6–7) says the same to eval authors.
