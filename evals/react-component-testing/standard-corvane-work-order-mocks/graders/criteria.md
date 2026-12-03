---
type: llm
weight: 1
---

The response satisfies ALL of the following:
1. It says MSW 3 replaced `onUnhandledRequest` with `onUnhandledFrame` and ignores the old key, so the default warning applies. It also says that even the `"error"` strategy fails only the request, not necessarily the test, so the test is made to fail by recording unhandled requests and asserting in `afterEach` that none occurred.
2. It types the handlers with the types generated from the OpenAPI file (for example the response-body generic of `http.get`), and rejects Pact for calls from the browser to the API because the generated types and the API-diff check cover them.
3. It replaces `delay(2000)` with `delay("infinite")` (or an equivalent hold that never resolves during the test), so the loading state is held deterministically rather than by timing.
4. It says coverage must `include` all of `src`, because without it files no test imports are left out of the report. It also says each `/* v8 ignore */` comment is an exclusion that needs a listed reason and the product owner's approval; only machine-generated code is excluded without approval.
5. It judges the two figures separately: lines at 96% is above 90%, so the product owner may waive that gap after reviewing it and recording comments; branches at 89% is at or below 90%, so it cannot be waived and must be raised to 100%.
Fail if any of the 5 is missing.
