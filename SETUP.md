# Setting up a new machine

For working on this repository (not for using the plugin). macOS, Linux or WSL2.

## What you need

| Tool | Needed for |
|---|---|
| `git`, `bash`, `python3` (CI uses 3.12) | everything |
| The packages in `requirements-dev.txt` | the governance gate and the tests |
| `gh`, signed in with the `repo` and `project` scopes | issues, pull requests and the project board |
| `claude` CLI | only the paid model tests and evals |

## Steps

1. Clone the repository from GitHub.
2. `python3 -m pip install -r requirements-dev.txt` (in a virtual environment if your system asks for one).
3. Check the machine. Both commands are free and should end with no failures:
   - `bash scripts/lint-all.sh`
   - `bash tests/run-smoke-tests.sh scripts schemas arch`
4. Restore the project-board state, which git ignores:
   `cp discovery/fresh-eyes/handoff/github-project-state.json scripts/github-project/.state.json`
5. Optional, search memory: the notes under `.sdlc-memory/tree/` are in git, but the search index is not.
   Rebuild it with `bash scripts/memory/run.sh scripts/memory/ingest.py .sdlc-memory/tree/self/*/*.md`.
   Keyword search works without anything else. The larger search libraries (about 220 MB) install only if you
   run `bash scripts/memory/bootstrap.sh`.
6. Optional, Claude Code notes: the auto-memory folder lives in your Claude Code settings folder
   (`projects/<this repository>/memory/`), not here. Copy it across or start fresh.
7. Optional, Work Timeline: the `**Claude prompt**` and `**Interruption**` issue comments come from a user-level
   `UserPromptSubmit` hook that is not in this repository. Clone `shafibabar/work-timeline` anywhere and add its
   `hooks/log-prompt.py` to your user-level Claude Code settings. The page is
   https://shafibabar.github.io/work-timeline/ and needs a classic GitHub token with `repo` and `read:project`.
   An empty `.work-timeline-off` file opts a repository out.

Next, read `CLAUDE.md`, then `discovery/fresh-eyes/HANDOFF.md` for where the work is.
