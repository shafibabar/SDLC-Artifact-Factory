---
max_turns: 8
timeout_seconds: 300
allowed_tools: [Read, Glob, Grep, Skill]
---

I'm the product owner for **Tidewick**, a small web app where members of a community allotment book plot visits and tool-shed slots. It is on the **lean** profile: one React + TypeScript app, Vitest and Testing Library, a handful of components. To keep the component tests cheap, the developer proposes:

1. Because we are lean, skip mutation testing entirely and set the Vitest coverage threshold to 80% of lines and branches.
2. Run CI on Node 20, since that is what everyone's laptop has.
3. Find elements with `getByTestId` everywhere (we'll add `data-testid` attributes), and trigger clicks and typing with `fireEvent`.
4. jest-axe runs in our Vitest tests and passes, so colour contrast and touch-target size are covered; we can skip any accessibility scan in a real browser.
5. The booking form calls our own `useBookings` hook, which fetches from the API. In the form's tests, replace that hook with `vi.mock('../hooks/useBookings')` so no network is involved.

Please confirm or correct each point.

Use this plugin's react-component-testing skill. Answer in your reply, not in a file, and keep it to about 300 words: one direct answer per point, with only the few lines of configuration or code needed.
