# GitHub Project Sync Tooling

Tracks this repo's own plan/execute workflow against the **SKILL GEN Project**
(github.com/users/shafibabar/projects/1). This is dev tooling for working on
*this* repo — it is not part of the SDLC Artifact Factory plugin shipped to
downstream products, which is why its slash commands live under `.claude/`
(session-only commands/settings) rather than the plugin's own `commands/` dir.
See `INVESTIGATION.md` at the repo root for how the field/mechanism choices
below were determined.

## Prerequisites

- `gh` CLI installed and authenticated: `gh auth status`
- Required scopes: `repo`, `project`. If missing:
  ```
  gh auth refresh -s repo,project
  ```
- Python 3 (stdlib only, no extra packages).

## Workflow

```
plan-start "<title>"          issue created, added to Project, Status: Todo -> In Planning
save-draft add/update/reject  iterate on the sub-issue table during planning (local only)
plan-exit [--confirm]         print draft for review, then (on --confirm) create
                               sub-issues + wire dependencies + parent -> In Progress
exec-start <n>                branch + draft PR for sub-issue #n, Status -> In Progress
exec-complete <n> "<msg>"     commit + push, Status -> In Review (stops there — manual after)
```

Every command that mutates GitHub only runs when explicitly invoked (or, for
`plan-exit`, only when `--confirm` is passed) — invoking the command *is* the
approval checkpoint. For a default-branch sub-issue (no `--base` at
`exec-start`), nothing past "In Review" (review, merge, close) is automated
by this tooling — that path lands directly on the default branch and still
needs a real human review gate.

For a sub-issue started with `exec-start <n> --base <branch>` (the
issue-level-integration-branch pattern, D025), `exec-complete` goes further:
it also marks the PR ready, merges it into `<branch>`, closes the sub-issue
with a comment referencing the merged PR, and sets Status -> Done. This is
necessary, not just convenient — a `--base` PR deliberately never carries
`Closes #N` (see `exec_start.py`'s docstring: claiming that on a PR that
merges into something other than the default branch would falsely mark the
issue closed before the real work reaches `main`), so GitHub's own
auto-close mechanism never fires for these sub-issues on its own. Without
this, a `--base` sub-issue's PR can merge cleanly and the sub-issue still
sits open forever — this happened for real on issues #112-#115 and
#122-#124 before this behavior was added (2026-07-23).

## Commands

Run from the repo root: `python3 scripts/github-project/<script>.py ...`
(the paired slash commands in `.claude/commands/` wrap these.)

### `plan_start.py "<title>" --labels <l1,l2,...> [--body "<body>"] [--priority P0-P3] [--complexity XS-XL] [--severity S1-S4]`
Creates the parent issue, adds it to the Project, sets Status Todo -> In
Planning, and tracks it as the active plan in local state. Fails if a plan is
already active. `--labels` is required — at least one of `discovery`, `agent`,
`skill`, `bug`, `documentation`, `enhancement` (comma-separated for more than
one). Every issue, sub-issue, and PR this tooling creates must carry one of
these (Shafi's decision, 2026-07-24); an unknown or empty label set fails
before the GitHub mutation ever runs. The optional triage flags are written
to the board as Triaged values (see [Insights fields](#insights-fields-and-charts)).

### `plan_status.py <planning|in-progress|in-review|done>`
Updates the Status of the currently tracked parent issue. `done` maps to the
board's existing "Done" option — a manual convenience for closing out the
parent once all sub-issues have actually merged; nothing infers this
automatically. Marking `done` also clears `current_plan` from local state —
this is what frees `plan_start.py` to begin the next plan; every other status
value leaves `current_plan` in place.

### `save_draft.py add|update|reject|list|clear`
Local-only, no GitHub calls. Keyed by a stable draft id (`d1`, `d2`, ...):

```
save_draft.py add --title T --description D --labels l1,l2 [--depends-on d1,d2] [--sequence 3.a]
save_draft.py update <id> [--title T] [--description D] [--labels l1,l2] [--depends-on d1,d2] [--sequence 3.a]
save_draft.py reject <id>
save_draft.py list
save_draft.py clear
```

`--labels` is required on `add` (same canonical set as `plan_start.py`) and
optional on `update`. `plan_exit.py --confirm` applies each row's labels when
it creates the sub-issue.

`update` only touches the fields you pass; other rows are never rewritten.
`reject` deletes the row entirely and strips it from every other row's
`depends_on` list. `depends_on` values reference other draft ids and are
resolved to real issue dependencies at `plan-exit` time.

Sequence values use dotted-letter notation (`1`, `2`, `3.a`, `3.b`, `4`) —
rows sharing a leading number are parallel/unordered relative to each other.
A non-matching value is a warning, not a hard error (it's a free-text field).

### `plan_exit.py [--confirm]`
Without `--confirm`: prints the draft table, mutates nothing. With
`--confirm`: creates each row as a **native GitHub sub-issue** of the parent
(`parentIssueId` on `createIssue` — the modern sub-issue relationship, not a
body-text convention), adds each to the Project (Status: Todo), sets its
`Sequence` field, wires cross-sub-issue dependencies via the native issue
**Relationships** mechanism (`addBlockedBy` — this is an issue-level linked-
issues feature, not a Project item field), then moves the parent to
Status: In Progress and clears the draft.

Safe to re-run: rows already created (tracked in local state) are skipped on
retry, so a failure partway through a batch won't duplicate issues.

### `exec_start.py <sub-issue-number> [--base <branch>]`
Creates branch `issue-<n>-<slug-of-title>`, an empty starting commit (so a
draft PR can open immediately with `Closes #<n>` in its body), pushes, opens
a **draft PR**, and moves the sub-issue to Status: In Progress. It always
branches from current HEAD, and the PR targets the branch it was cut from:
the default branch when run there, and otherwise the branch you are on
(e.g. a wave branch that sub-issue PRs merge into rather than the default
branch; #1510). `--base <branch>` names the target explicitly and wins;
current HEAD must already be that branch when this runs. Run from another
sub-issue's `issue-<n>-…` branch it refuses unless `--base` is given, which
is how the issue-level integration-branch pattern passes it. The PR body is adjusted accordingly (`Closes #<n>` only
applies when merging into the default branch; a `--base` PR states plainly
that it doesn't auto-close the issue). The PR's labels are not chosen
separately — it mirrors whatever labels are already on sub-issue `<n>`, since
that issue is the single source of truth for what the work is.

### `exec_complete.py <sub-issue-number> "<commit message>"`
Commits **currently staged changes** (does not `git add` anything for you —
stage what you want committed first), pushes, moves the sub-issue to
Status: In Review. The commit message's subject line is whatever is passed
in, but the tool always appends a deterministic `git diff --staged --stat`
block as the body — every commit objectively records which files changed
regardless of how descriptive the subject line is. Fails fast with a clear
error if nothing is staged.

In Claude Code's auto mode, the permission classifier may refuse
`exec_complete.py` on a sub-issue whose PR targets `main`, reading it as a
merge into `main` (seen on #1552 and #1554, 2026-12-03). It does not merge
there. The same steps by hand:

1. Commit and push the staged close-out.
2. Check that CI is green (`gh pr checks <pr> --watch`), then run `gh pr ready <pr>`.
3. Set the board with `python3 -c "from ghp import project;
   project.set_status(project.find_item(<n>)[1], 'in_review')"`, run from
   this folder.

After the product owner merges, set it to `'done'` the same way, and set
`executions.<n>.status` in `.state.json`.

If `exec_start.py` recorded a `--base` for this sub-issue, it doesn't stop
at In Review. It first waits for the CI checks of the pushed commit (up to 45
minutes, so run it in the background) and merges only if they are green
(`ghp/checks.py`). A failed check, or no check appearing within 3 minutes,
leaves the PR unmerged and the sub-issue In Review; fix it, then run the same
command again (with nothing staged it only retries the merge). Then it runs `gh pr ready`, `gh pr merge --merge
--delete-branch` against that base, `gh issue close --reason completed`
with a comment naming the merged PR, and sets Status: Done. Without a
recorded `--base`, behavior is unchanged — stops at In Review, review/
merge/close manual.

## Insights fields and charts

The board carries 14 reporting fields (#1266) that the 15 Insights charts slice
by: Hierarchy, Work-Type, Campaign, Branch-Type, Merge-Target, Priority,
Severity, Complexity, Effort-Points, Cycle-Days, Duration, Dependency,
Blocked-By and Data-Source, plus the 14-day `Sprint` iteration field. The chart
catalog, and how to read each chart, is in `discovery/insights/charts.md`.

- **Rules:** `ghp/insights.py`, pure functions, tested by
  `tests/scripts/github-project-insights.test.py`. Every value comes from
  evidence: labels, sub-issue links, PR head/base, lines changed, blocked-by
  links, and created/closed dates.
- **Go-forward:** `plan_start`, `plan_exit`, `exec_start` and `exec_complete`
  call `ghp/insights_sync.sync()` on the items they touch. Priority, Complexity
  and Severity given with `--priority/--complexity/--severity` (on
  `plan_start` or `save_draft add|update`) are written as
  `Data-Source=Triaged`, and nothing ever overwrites them. A sync failure only
  warns; it never fails the command.
- **Backfill / resync:** `python3 scripts/github-project/backfill_insights.py`
  prints the per-field distribution and the pending write count. Add `--apply`
  to write. It's idempotent, so re-run it at the end of a campaign: `sync()`
  doesn't recompute a parent's roll-up Complexity from all of its children,
  and the backfill does. A full first run is about 19k writes and 75 min.
- **Setup:** `setup_insights_fields.py` creates any missing field
  (check-before-create) and sets the Sprint iterations from
  `config.SPRINT_START / SPRINT_DAYS / SPRINT_COUNT`.
- **Sprint horizon:** `SPRINT_COUNT = 14` covers sprints up to **2027-01-03**.
  Past that date, later items are labelled with the last sprint. To extend, first
  fix the year that sprint names hard-code (`insights.sprint`, `project.sprint_plan`),
  then raise the count, run `setup_insights_fields.py`, then
  `backfill_insights.py --apply`. Rewriting iterations can reset item values,
  and the backfill restores them.
- **Charts have no API.** They live only in the Insights UI.
  `discovery/insights/chart-build-guide.html` holds the exact settings for
  rebuilding them.

## Local state

`scripts/github-project/.state.json` (gitignored — per-machine, not a durable
artifact) holds the active plan, the in-progress draft, and per-sub-issue
tracking (project item ids, branches, PR urls) so repeat invocations don't
need to re-query GitHub for ids they've already resolved. If it's missing or
stale, commands that need an id not in local state (`exec-start`,
`exec-complete`) fall back to a live GraphQL lookup by issue number.

## Field/status mapping

The board's Status field already had near-miss options before this tooling
existed (`Todo` not `To Do`, `In progress` not `In Progress`). Per decision
on 2026-07-22, the tooling reuses the existing options rather than creating
duplicates — see `scripts/github-project/ghp/config.py` for the exact
option-id mapping and `INVESTIGATION.md` for the full field inventory.
