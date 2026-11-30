---
max_turns: 8
timeout_seconds: 300
allowed_tools: [Read, Glob, Grep, Skill]
---

I'm the product owner for **Fernlog**, a watering-rota app for community gardens, on the **lean** profile. It is one React + TypeScript web app and one Go API (chi, PostgreSQL), each shipped as a Helm chart. Component tests already run in Vitest. I want browser end-to-end tests with Playwright, kept cheap because we are small. My plan:

1. No separate test environment. The Playwright journeys (sign up, create a garden, log a watering, delete the garden) run against our shared staging environment. The base URL comes from an `E2E_BASE_URL` environment variable, so a developer can also point it at a local Docker Compose stack.
2. Run the whole Playwright suite on every pull request, so problems show up before merge.
3. Chromium only, on every run including the release run. Three browsers is overkill for a product this size.
4. After the run, post the HTML report to the team chat. Nobody needs to sign it off.

Please tell me what to change in this plan. Use this plugin's react-e2e-testing skill, and answer in your reply, not in a file. Keep it short: at most about 250 words.
