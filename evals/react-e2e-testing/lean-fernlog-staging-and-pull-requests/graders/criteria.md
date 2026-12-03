---
type: llm
weight: 1
---

The response satisfies ALL of the following:
1. It says the browser journeys run in a throwaway Kubernetes (kind) cluster created for the run, and that this applies at the lean size too. It rejects both shared staging and Docker Compose as the place the journeys run (decision D048, end-to-end testing #1491; D048 item 2).
2. It says the suite refuses any target that is not its own run's cluster, so pointing `E2E_BASE_URL` at staging must not work. It allows one exception: a guarded, read-only UI smoke test that runs after a promotion to a deployed environment and never changes data (decision D048, React end-to-end #1502). An answer that keeps the data-changing journeys on staging fails.
3. It rejects running the full browser suite on every pull request: the journeys run nightly and before each release, and component tests give the pull-request feedback (decision D048, React end-to-end #1502).
4. It says the release run uses Chromium, Firefox and WebKit, including at lean; Chromium alone is acceptable for the other runs (decision D048, React end-to-end #1502; D048 item 2).
5. It says the test report is approved by the product owner, so posting it to chat with no sign-off is not enough (decision D048 item 5).
Fail if any of the 5 is missing.
