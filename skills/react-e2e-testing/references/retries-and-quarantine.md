# Retries, Flaky Tests and Quarantine

Self-contained. Read when a browser test fails intermittently, when wiring the verdict, or when reviewing how a pipeline re-runs tests. **The policy is `test-pyramid`'s**: one automatic retry at the end-to-end layer and none below it; a pass on the retry is flaky, not green; quarantine with an issue and a deadline; deletion only with a record. Quarantine is a list file (product owner, 2026-11-28). This file holds how Playwright makes that real. Run on 2026-11-30 with Playwright 1.65.1.

## The settings

| Setting | Effect | Seen |
|---|---|---|
| `retries: 1` | A failed test runs once more, in a new worker | No third attempt |
| `trace: "on-first-retry"` | The retry is recorded (`trace.zip`); with `retries: 0` nothing would be | Trace written for the retry |
| `failOnFlakyTests: true` (blocking selections) | A test that passed only on the retry fails the run | Playwright exit 1; with the option off, exit **0** for the same flaky test |
| `forbidOnly: true` | A `test.only` or `describe.only` fails the run before any test | "item focused with '.only' is not allowed due to the 'forbidOnly' option" |

The verdict is `check-react-e2e-run.sh`, not Playwright's exit status: it also fails a skip, a test with no trace id, a scan that missed a rule, a wrong target, a missing browser and an uncovered Must Have criterion.

| First attempt | Retry | Verdict |
|---|---|---|
| pass | none | passed |
| fail | pass | **FLAKY**: the run fails; the report records it with the trace id of the failed attempt |
| fail | fail | **FAILED** |
| error outside a test (a refused target, a `.only`, a broken quarantine line) | none | **FAIL** with the error |
| no test ran, or no report | none | **INVALID** (exit 4): nothing is concluded |

## Quarantine

`e2e/quarantine.txt`, one line per test, written in the same change that quarantines it:

```text
# <full test title> | <issue URL> | <deadline YYYY-MM-DD>
AC-US-1.2 the catalogue pages through every puzzle | https://<tracker>/issues/<n> | 2026-12-14
```

| Rule | Mechanism | Seen |
|---|---|---|
| Out of the blocking run | The configuration turns each title into a `grepInvert` pattern | A listed flaky test did not run in `journeys`; the run passed |
| Still runs, without blocking | `run-react-e2e-suite.sh quarantine` runs only the listed tests with `failOnFlakyTests` off; each result is printed `QUARANTINED-…`, never as a pass | `QUARANTINED-FLAKY ... proves nothing, does not block`, exit 0 |
| An issue and a deadline | A line without all three fields stops the run | `FAIL QUARANTINE` (script test, fake input) |
| Red at the deadline | From the day after the deadline, every selection fails | `FAIL EXPIRED ... ended on 2026-11-29` |
| No silent rot | A listed title that matches no test fails the quarantine selection | `FAIL STALE` (script test, fake input) |
| Unproven meanwhile | A Must Have criterion whose only test is quarantined is `UNCOVERED` | Script test |

Never `test.skip`, `test.fixme` or `describe.skip` (a deletion with no record; the checker fails any skipped test), never a retry loop inside a test, never `--retries=2`, never re-running the workflow until it is green.

A flaky result is a finding: record it with its trace id; on the second flake across recent runs, quarantine it. The issue says the test, the runs and trace ids, what is unproven while it is out (which `AC-US-n.m`), the suspected cause (waiting on the wrong thing, shared data, order, a slow remote load) and the deadline. Before the deadline: fix the cause and delete the line, or delete the test with a record of what proves the behaviour now. A growing list points at the waits, the data or the environment, not at the tests one by one.
