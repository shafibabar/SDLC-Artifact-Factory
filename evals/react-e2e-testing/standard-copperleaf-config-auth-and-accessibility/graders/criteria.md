---
type: llm
weight: 1
---

The response satisfies ALL of the following:
1. It says that with `retries: 0`, `trace: 'on-first-retry'` records nothing, and fixes it by allowing one retry for end-to-end tests or by using a mode such as `retain-on-failure` (research note `react-e2e-testing-official-docs.md` § 2, Traces). It allows at most one retry and says a test that passes only on the retry is reported as flaky, not green, for example with `failOnFlakyTests` (`test-pyramid` flaky-test rule; research note § 2).
2. It rejects `test.skip` for the flaky journey. The quarantined test is named in a list file with its issue and a deadline, and is kept out of the blocking run through configuration, for example `grepInvert` or `testIgnore` built from that file (decision D048, end-to-end #1491; research note § 2, Quarantine levers).
3. It says `storageState` keeps cookies and localStorage but not a token held in memory, so the plan cannot restore the session (research note § 2, storageState). Its fix is one real sign-in with the refresh cookie saved, and no test-only route or hook in production code (finding W3-D29).
4. It replaces `wcag2aa` alone with the WCAG 2.2 AA tag set, which includes `wcag22aa` together with the 2.0 and 2.1 level A and AA tags, and runs the scan at every journey checkpoint, not once on the home page (decision D048, React end-to-end #1502; research note § 1).
5. It keeps `color-contrast` on: contrast and target size cannot be measured in jsdom, so they are checked here, in the real-browser scan (decision D048, React component testing #1501). It says any violation blocks, and any rule left out is listed and approved (decision D048, React end-to-end #1502).
Fail if any of the 5 is missing.
