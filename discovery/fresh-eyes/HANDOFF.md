# Cold start: where the work is (2026-12-04)

**Now:** nothing is in progress. The synthesis follow-through (parent #1566, #1567 to #1570, decisions D050) is merged to `main`. Next, each needing its own "go": synthesis packages 3, 5, 6 and 7. One follow-up approved for after the merge: extend the board's sprints and re-sync the Sprint field.

| Sub-issue | What | State |
|---|---|---|
| #1567 | Decisions recorded; licence line | merged (PR #1571) |
| #1568 | Synthesis package 1: hooks stay in their lane | merged (PR #1572) |
| #1569 | Synthesis package 2: records and checks tell the truth | merged (PR #1573) |
| #1570 | The four remaining agents; close the Architecture Review | merged (PR #1574): 13 of 13 agents, campaign closed |

Waiting: synthesis packages 3, 5, 6 and 7 (`12-synthesis.md`). Skill waves 4 to 9 are parked (D050).

**Already on `main`:** skill Waves 1 to 3 (Wave 3: PR #1535, merge `e4271a7`), the agent pass (#1539, PR #1555, merge `29c4acc`, D049; 9 of 13 agents at the P5 standard) and discovery passes 09 to 12 (PR #1565). Their work branches were deleted after merging.

## Where Wave 3 is recorded

| What | Where |
|---|---|
| Parent issue (decisions, check-ins, follow-ups in its comments) | #1450 |
| Decisions (authoritative, with every follow-up) | `.sdlc-memory/tree/self/decisions/D048.md` |
| Audit findings | `discovery/fresh-eyes/wave-3-findings.md` and `wave-3/` |
| Research notes from `go-contract-test`'s interrupted first attempt | `discovery/fresh-eyes/handoff/go-contract-test-notes.md` (its sections 11 and 12 are superseded by D048's decisions of 2026-11-28) |
| Per-skill record (eval runs, diagnoses, grader changes) | comments on each sub-issue |
| Original campaign plan | `discovery/fresh-eyes/handoff/fresh-eyes-plan.md` |
| Project-board tooling state (normally gitignored) | `discovery/fresh-eyes/handoff/github-project-state.json` |
| Setting up a new machine | `SETUP.md` |

## Wave 3 at a glance

- **Done:** 24 skills rebuilt (sub-issues #1456 to #1502 and follow-ups #1507, #1510, #1512, #1514, #1518); close-out batches 1 to 4 (test-pyramid, pipelines and deployment, chaos/makefiles/config/performance/NFR/SLO/Python build skills, WCAG 2.2 and the small fixes); catalog and gate green.
- **Eval re-runs after the close-out edits (#1503):** pass: bdd-feature-file, go-chaos-test, go-e2e-test, go-unit-test, mock-generation, nfr-specification, python-chaos-test, python-contract-test, python-e2e-test, python-load-test, react-e2e-testing, uat-plan.
- **Follow-ups done 2026-12-02 (option A for both), merged into the wave branch:**
  - #1533 `python-unit-test` (PR #1536): two give-away cases replaced by harder ones written by a fresh subagent, frozen `e8b8abc`; evals pass 3/3, delta +0.89 (was about 0). Skill unchanged. Also fixed the eval runner on stock macOS (BSD `mktemp`).
  - #1534 `test-pyramid` (PR #1537): `lean-plotkeeper-skip-the-heavy-testing` trimmed from 7 to 5 criteria (logged grader change); skill 3.2.3 adds the full exclusion rule and front-end 100% to the lines every answer states; evals pass 3/3, delta +1.00.
- **Grader changes after freeze** (each logged on #1503): go-unit-test criterion 2, mock-generation criterion 5, three test-pyramid criteria and one more (all: the approved test-support class, or gobco used strictly, per D048).
- **Deferred by decision:** circuit breaker, bulkhead and retry in the Go and Python build skills; front-end performance, load and chaos testing (later wave); new pipeline jobs and make targets (with the pipeline skills' rebuild); the agent pass after `main` (since done, #1539); the #1477 Python build-skill leftovers; go-e2e ports reaching Helm values; TypeScript 7.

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
  6. CI passes (macOS runs only when scripts, tests, hooks or workflows changed), the PR body is written, and the PR is merged.
  
  A wave-level audit does not replace the per-skill discovery: decisions and neighbouring skills change between the two.
- **Lab rules** for any subagent that runs real tools (Docker, kind, Go, Python, Helm) on the product owner's laptop. They come from an incident on 2026-11-28 (#1495), when a subagent ran `docker builder prune -f` and cleared the machine's whole build cache. Put these lines in every lab brief:
  - Never run machine-wide cleanup (`docker builder prune`, `docker system prune`, `docker image prune -a`, `kind delete clusters --all`). Remove only the named objects the lab created (containers with `docker rm -v`).
  - Run Go only with `GOROOT`, `GOPATH`, `GOCACHE` and `GOBIN` inside the lab folder and `GOTELEMETRY=off`, never a bare `go` command. Keep kube and Helm state in the lab folder too (`--kubeconfig`, `KUBECACHEDIR`, `HELM_*_HOME`), and never create or change `~/.kube/config`. Install Python packages only into a venv in the lab folder.
  - After each lab, check Docker (`docker system df`, images, networks, volumes), `~/.kube` and `~/Library/Application Support/go` against their state before the lab, and report any difference to the product owner.
- CLAUDE.md § Work Record: detailed issue comment after each step (every eval run included), each thing written once, short commit messages, a PR body with "Eval changes after freeze".
- Check the eval verdict yourself before `exec_complete.py`; for a sub-issue it merges with no review gate (it checks CI, not evals).
- Eval budget up to $7 per run; $450 ceiling for the wave. Stop and show the position if a skill keeps failing.
- A run hit by a usage limit is invalid, not a failure: check per-attempt errors before judging a result, then re-run after the reset.
- A frozen grader changes only when shown wrong (verify, original author makes the smallest edit, log it).

## Lessons that cut eval re-runs

- Replies fail mostly because a rule is followed but not **said**. Each rebuilt skill has "What every answer states".
- Long replies hurt: tell the skill to answer as briefly as asked.
- Tell eval authors: at most 5 criteria per case, each raised by the prompt, no required mechanism where several work.
- **The eval judge never sees the prompt.** `claude plugin eval`'s judge (a small model by default) gets only the reply and the criteria. A criterion fails when its qualifier, such as the product size, the figure or the exception, sits only in the prompt or in another paragraph of the reply. Write each "What every answer states" sentence with every qualifier inside it. Diagnose a unanimous failure by giving the judge model only the criteria and the reply: `claude -p --model haiku`. The eval-author brief (`skills/skill-authoring-standards/templates/eval-author-brief.md`, items 6–7) says the same to eval authors.
