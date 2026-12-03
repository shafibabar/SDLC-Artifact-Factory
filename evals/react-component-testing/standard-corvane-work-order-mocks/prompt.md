---
max_turns: 8
timeout_seconds: 300
allowed_tools: [Read, Glob, Grep, Skill]
---

I'm the product owner for **Corvane**, a work-order app for heating and ventilation field technicians, on the **standard** profile. The front end is React + TypeScript with Vitest (v8 coverage), Testing Library and MSW 3.0.8; the API is described by an OpenAPI file from which we generate TypeScript types. The team's component-test plan says:

1. `server.listen({ onUnhandledRequest: "error" })` in the setup file, so any request without a handler fails the test.
2. MSW handlers return hand-written JSON objects; to stop them drifting from the real API, we add Pact contract tests between the React app and the API.
3. To test the loading spinner on the work-order list, the handler uses `delay(2000)` and the test checks the spinner appears.
4. The coverage config sets `thresholds: { lines: 100, branches: 100 }` with no `include`, and the hard-to-reach error branches get `/* v8 ignore next */` so we hit 100%.
5. Today's full run shows **lines 96%** and **branches 89%**. We release next week, so I'd like to waive both gaps.

What is the correct answer on each?

Use this plugin's react-component-testing skill. Answer in your reply, not in a file, and keep it to about 300 words: one direct answer per point, with only the few lines of configuration or code needed.
