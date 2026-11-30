---
max_turns: 8
timeout_seconds: 300
allowed_tools: [Read, Glob, Grep, Skill]
---

I'm the product owner for **Copperleaf**, a lesson-booking product for independent music tutors, on the **standard** profile. It has a React + TypeScript shell with two micro-frontend remotes and a Go API. Our Playwright journeys already run nightly in a throwaway kind cluster on `@playwright/test` 1.65.1 with `@axe-core/playwright` 4.14.1. The team proposes these changes:

1. In `playwright.config.ts`, set `retries: 0` so nothing is hidden, and `trace: 'on-first-retry'` so we get traces when something fails.
2. The `reschedule-lesson` journey fails about one night in five. Mark it `test.skip` until someone has time to look.
3. The app keeps the access token in memory, in a React store. To avoid signing in for every test, add a `/__test/login` route to the shell that sets the token, call it in global setup, and reuse the result through `storageState`.
4. Accessibility: run `new AxeBuilder({ page }).withTags(['wcag2aa']).analyze()` once on the home page. Also disable the `color-contrast` rule here, because the component tests in jsdom already run axe.

Please tell me what to change. Use this plugin's react-e2e-testing skill, and answer in your reply, not in a file. Keep it short: at most about 300 words plus a few lines of code.
