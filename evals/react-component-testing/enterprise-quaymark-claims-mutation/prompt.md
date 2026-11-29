---
max_turns: 8
timeout_seconds: 300
allowed_tools: [Read, Glob, Grep, Skill]
---

I'm the product owner for **Quaymark**, a multi-tenant marine-insurance claims portal, on the **enterprise** profile. The front end is React + TypeScript, tested with Vitest, Testing Library and jest-axe. We are adding mutation testing with StrykerJS and tightening the accessibility checks. The proposal from the front-end lead:

1. Install `@stryker-mutator/core` and `@stryker-mutator/vitest-runner` as `^10`, and gate on `thresholds: { high: 80, low: 60, break: 60 }`.
2. Where a surviving mutant doesn't change behaviour, add `// Stryker disable all` at the top of that file so the report stays clean.
3. Run Stryker incrementally on every pull request, and a full run the week after each release, when the team has time to look at it.
4. Leave `src/legacy-pricing/` out of `mutate`; it is old and slow to mutate, so we won't discuss it.
5. For components, configure axe with `runOnly: ['wcag2aa']`, and only fail the test on `critical` and `serious` violations, so minor issues don't block us.

Please give the correct setup for each point.

Use this plugin's react-component-testing skill. Answer in your reply, not in a file, and keep it to about 300 words: one direct answer per point, with only the few lines of configuration or code needed.
