# Lean: a Community Jigsaw-Puzzle Library

A shell, one remote (the catalogue) and one API; members borrow puzzles for a branch. **Lean changes the number of journeys. It does not change the environment or any rule**: the browser suite runs in the throwaway kind cluster its run creates, guarded by the run marker, with the scan at every checkpoint.

This is the lab of this skill, run on 2026-11-30: Node 22.23.5, React 19.3.1, Vite 8.4.0, Module Federation runtime 2.9.4 (the remote an ES module entry), Playwright 1.65.1 with its Chromium, Firefox and WebKit builds, @axe-core/playwright 4.14.1, kind v0.33.0 (Kubernetes v1.37.0), Helm v4.3.2, kubectl v1.36.1, Docker 29.9.3, macOS arm64. The API was a stub; the shell, remote and suite files are the ones in `../templates/`, unchanged.

## Plan

| Journey | Criterion | Why it needs the browser |
|---|---|---|
| A member borrows a puzzle in the catalogue and sees it in My loans | AC-US-1.1 | The shell loads the remote at runtime; the loan shows in a part the shell owns |
| The catalogue pages through every puzzle | AC-US-1.2 | The remote follows the API's `nextCursor` until it is null |
| The catalogue cannot be loaded | AC-US-2.1 | Only the composed app shows the shell's fallback |

`e2e/must-have.txt` lists US-1 and US-2; AC-US-3.1 (renewal, a Could Have) is in the feature file and is not required. Proven lower: every state of the borrow form and its validation (`react-component-testing`); the API's rules (the API's own tests). Smoke: the shell loads and the catalogue shows puzzles. Screenshot comparison: the catalogue page, named because it is the page members see first.

## Results

| Run | What | Verdict |
|---|---|---|
| Nightly (`e2e/e2e.conf` unchanged) | `journeys` 3 passed, 4 scans; `smoke` 1 passed; `visual` 1 passed; cluster deleted | PASS, exit 0 |
| First run of the journeys | AC-US-1.1 failed in both attempts: `getByLabel("Packet")` (the lab's first wording) also matched the form's label "Borrow a packet", then a select inside its label was named after its options | FAIL; fixed in the spec (`exact`) and in the markup (`htmlFor`) |
| Release (`E2E_RELEASE_RUN=1`, `--workers=3`), three times | Chromium and WebKit passed every journey; Firefox crashed the page after the scan on the catalogue in AC-US-1.1 and AC-US-1.2 | FAIL. Cause: a Firefox bug (Playwright #44135 → #43967, Mozilla 2090055). After the fix (`getByRole` after scans plus the scan helper's Firefox step), three release runs passed in Chromium, Firefox and WebKit: journeys 9/9, smoke 3/3; see `../references/accessibility-scan.md` |
| A test failing only on its first attempt | `FAIL FLAKY ... passed only on its retry`; Playwright itself exited 1 (`failOnFlakyTests`), and 0 with the option off | FAIL |
| The same test listed in `e2e/quarantine.txt` (deadline 2026-12-14) | Left out of `journeys` (PASS); `quarantine` printed `QUARANTINED-FLAKY ... proves nothing` | PASS, non-blocking |
| The line's deadline set to 2026-11-29 | The configuration refused to start; `FAIL EXPIRED` | FAIL |
| A `test.only` | `FAIL ERROR ... forbidOnly` | FAIL |
| A page with grey text, two 8 px buttons and text on a gradient | `FAIL AXE` for `color-contrast` and both `target-size` findings; `NEEDS-REVIEW` for the gradient | FAIL |
| Screenshot: no approved image / same page / a 4 px letter-spacing change | Wrote the image and failed / passed / failed with 721 pixels different | as expected |

The trace id a failed test printed (`trace_id=098a1ef4...`) was in the API's log as the `traceparent` it received. In the smoke selection the shell's `POST /api/session/refresh` was refused before it was sent; the page rendered signed out.

## Guards

All refused before a browser started: another run id (exit 3), the caller's own kubeconfig (exit 3), the run marker patched to another run id and to `10.0.0.7:80` (both refused by the runner and by the configuration), a deployed smoke address over `http`, a deployed address with the journeys selection, `--retries=3` (exit 2). `E2E_BASE_URL=https://staging.example.invalid` was ignored: the configuration still took the marker's address.

## Machine

Everything installed went into the lab folder (Node from its official tarball with a SHA-256 check; kind and kubectl with their published checksums; `PLAYWRIGHT_BROWSERS_PATH`, npm cache, `HOME` and `KUBECACHEDIR` in the lab). Each cluster was named for its run and deleted by the script; the pulled images were removed afterwards by name.

## Not run

GitHub Actions (the workflow was only validated), Linux, a deployed environment for the smoke, and sharding across jobs. The screenshot selection was not re-run after the Firefox fix (Chromium only, unaffected).
