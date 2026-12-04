---
description: Rebuild one skill to the folder spec - discovery, research, rebuild, separately authored evals, then merge
argument-hint: <skill-name>
allowed-tools: Bash(python3 scripts/github-project/plan_start.py:*), Bash(python3 scripts/github-project/save_draft.py:*), Bash(python3 scripts/github-project/plan_exit.py:*), Bash(python3 scripts/github-project/exec_start.py:*), Bash(python3 scripts/github-project/exec_complete.py:*), Bash(python3 scripts/github-project/plan_status.py:*), Bash(tests/run-skill-evals.sh:*), Bash(bash scripts/lint-all.sh), Bash(bash scripts/validate-skill-structure.sh:*), Bash(git checkout:*), Bash(git pull:*), Bash(git push:*), Bash(git status:*), Bash(git diff:*), Bash(gh issue view:*), Bash(gh issue comment:*), Bash(gh pr view:*), Bash(gh pr checks:*)
---

Rebuild the skill `$ARGUMENTS`.

**Before starting:** the remaining skill waves are parked (D050). Go on only if the product owner asked for this skill.

Read `discovery/fresh-eyes/HANDOFF.md` § How the work is run (the working preferences and the lab rules), CLAUDE.md § Work Record (what to comment, when, and the exact bold lead-ins) and `skills/skill-authoring-standards/SKILL.md` (the rubric and the testing rules). They are the authority; this file only gives the order.

**Issue and branch.** One issue per skill, with scope, out of scope, owning agent, `sources:` (and banned sources), decisions that apply and "done when" (`/plan-start`, `/plan-exit`, or an existing issue). Start it with `/exec-start <n>` from the branch the work should merge into. Every issue and PR needs a label (discovery, agent, skill, bug, documentation, enhancement).

**The steps, in order.** Subagents do the heavy work, one at a time.

1. **Discovery.** A subagent audits the skill as it is now. Post the discovery comment.
2. **Research.** A second subagent researches what the rebuild needs from `research/` and official docs. Skip it when existing research covers it, and say so on the issue.
3. **Rebuild.** The rebuild writer works; the main session verifies: `bash scripts/validate-skill-structure.sh skills/<name>/SKILL.md`, `bash scripts/lint-all.sh`, the skill's script tests (`tests/run-smoke-tests.sh scripts`). Update the owning agent if needed.
4. **Evals.** A separate eval author, who never reads the rewritten skill, writes the cases (`skills/skill-authoring-standards/templates/eval-author-brief.md`). Commit them as `Freeze evals: <name>` before the first run.
5. **Eval runs** (`tests/run-skill-evals.sh <name>`, paid). Check each run's comment appeared, then add the diagnosis comment. A third subagent, which never reads the skill, grades failing replies. A frozen grader changes only when shown wrong, and the change is logged.
6. **Close.** In this same pull request: the CHANGELOG entry and any record the change makes out of date. Delete the skill's old `tests/skills/<name>.contract.sh`. Write the PR body with *Eval changes after freeze*. Check the eval verdict yourself, then `/exec-complete <n> "<message>"`: it waits for CI and merges when the PR targets a branch other than `main`.

A wave of several skills does not replace the per-skill discovery in step 1.
