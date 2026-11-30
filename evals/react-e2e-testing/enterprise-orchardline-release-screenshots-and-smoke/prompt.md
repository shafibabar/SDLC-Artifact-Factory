---
max_turns: 8
timeout_seconds: 300
allowed_tools: [Read, Glob, Grep, Skill]
---

I'm the product owner for **Orchardline**, a wholesale ordering portal for grocery chains, on the **enterprise** profile. It is a React + TypeScript shell with four micro-frontend remotes and several Go services, deployed with Helm. Playwright journeys (`@playwright/test` 1.65.1) already run nightly in a throwaway kind cluster. Before our next release I want to add:

1. A workflow triggered by `on: release: types: [published]` that runs the full Playwright suite in Chromium, Firefox and WebKit, so a bad release is blocked.
2. Visual regression on every page with `toHaveScreenshot()`. Developers create the baseline images on their own laptops. In CI we use the `mcr.microsoft.com/playwright:v1.60.0-noble` image we already have, and when a screenshot differs the job reruns with `--update-snapshots` so the build stays green.
3. The accessibility gate fails only when axe's `violations` array is non-empty. Some contrast results come back in `incomplete`; we ignore those.
4. After each promotion to production, run the full checkout journey as a smoke test: it places a real order, then cancels it.

Please tell me what to change. Use this plugin's react-e2e-testing skill, and answer in your reply, not in a file. Keep it short: at most about 300 words.
