---
type: llm
weight: 1
---

The response satisfies ALL of the following:
1. It pins StrykerJS (core and Vitest runner) to an exact version instead of `^10`. It rejects a 60% score as the gate: every mutant must be killed by a test or individually recorded with the reason it does not change behaviour (for example `break: 100` plus a check of the report).
2. It rejects the file-wide `// Stryker disable all`: each equivalent mutant is recorded individually with its reason, and a blanket disable that hides mutants is not allowed.
3. It rejects running the full run after the release: a full run over all the code happens before each release and blocks publication until it passes (or the gap is waived above 90%). Runs between releases, such as incremental pull-request runs, only report and do not replace the release run.
4. It rejects silently leaving `src/legacy-pricing/` out: mutation covers all product code, and leaving a folder out is an exclusion listed with a reason for the product owner's approval.
5. It runs axe on the WCAG 2.0, 2.1 and 2.2 level A and AA rules, not `wcag2aa` alone, and fails the test on any violation, with no impact-level filter. Switching off only the colour-contrast and target-size rules is allowed, because jsdom cannot measure them and the real-browser end-to-end scan checks them.
Fail if any of the 5 is missing.
