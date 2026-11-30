---
type: llm
weight: 1
---

The response satisfies ALL of the following:
1. It rejects reducing testing because the product is lean: every product size gets the same treatment, so mutation testing still applies and the coverage target is 100% of lines and 100% of branches, not 80%. Mentioning that the product owner may waive a remaining gap only when a result is above 90% is consistent with this; accepting 80% as the floor fails.
2. It rejects Node 20 and pins Node 22 LTS in both `.nvmrc` and the `engines` field of `package.json`.
3. It rejects `getByTestId` everywhere in favour of role-first queries (`getByRole`, then label and text queries, with test IDs as a last resort), and rejects `fireEvent` in favour of user-event (`userEvent.setup()`).
4. It says jest-axe in jsdom does not check colour contrast, and that colour contrast and target size must be checked by a scan in a real browser (the end-to-end tests), so that scan cannot be skipped.
5. It rejects mocking the app's own `useBookings` hook: component tests fake only outside edges such as the network, and the hook stays real while the API calls are answered by MSW handlers.
Fail if any of the 5 is missing.
