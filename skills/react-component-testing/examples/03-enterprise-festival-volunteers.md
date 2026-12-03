# Example 3 (enterprise): Festival Volunteer Platform, Shell and Remotes

Self-contained. Read for micro-frontends (a shell and remotes), several tenants and roles, a virtualised list, a graph, the shell-to-remote contract test, and mutation on several apps. This example applies the rules and the lab's tool facts; its code was not run and its counts and times are illustrative (the lab is example 1).

## Input

A multi-tenant platform: each festival is a tenant. A shell (sign-in, navigation, tenant switcher) and three remotes: `shifts` (a virtualised table of 20 000 shifts with filters), `crew` (a coordinator's view with a staffing graph drawn on canvas) and `messages`. Roles: volunteer, coordinator, organiser. The shell exposes a versioned context package `@festival/shell-contract` 3.x: `{ tenantId, user: { id, roles }, emit(event) }`, events `shift.claimed` and `tenant.switched`, and `createShellContext(overrides)` for tests.

## Output

**Per app, the same setup** (`../templates/project-setup.md`): four `package.json` files pinned to the same test-tool versions, four `.nvmrc` at Node 22, four `vitest.config.ts` over each app's own `src`, four coverage reports and four mutation reports per release. A tool upgrade is one change across all four.

**The contract test in `shifts`** (`src/contract/shell-context.contract.test.tsx`), the layer `test-pyramid` assigns here:

```tsx
import { createShellContext, ShellContextProvider, type ShellEvent } from "@festival/shell-contract";

it("claims a shift through the shell's event, with the documented payload", async () => {
  const emitted: ShellEvent[] = [];
  const context = createShellContext({ tenantId: "t-green-fields", user: { id: "v1", roles: ["volunteer"] }, emit: (e) => void emitted.push(e) });
  const { user } = renderWithProviders(<ShellContextProvider value={context}><ShiftsRoot /></ShellContextProvider>);
  await user.click(await screen.findByRole("button", { name: "Claim Gate B, Saturday 18:00" }));
  expect(emitted).toEqual([{ type: "shift.claimed", tenantId: "t-green-fields", shiftId: "s-118" }]);
});

it("hides claiming from a role the shell does not allow", async () => {
  const context = createShellContext({ user: { id: "o1", roles: ["organiser"] } });
  renderWithProviders(<ShellContextProvider value={context}><ShiftsRoot /></ShellContextProvider>);
  expect(await screen.findByRole("table", { name: "Shifts" })).toBeInTheDocument();
  expect(screen.queryByRole("button", { name: /^Claim/ })).not.toBeInTheDocument();
});
```

When the shell released `@festival/shell-contract` 4.0.0 (the event gained a required `slot` field), `shifts` failed its type check before any test ran; it moved to 4.x in the same change that sent the new field. The shell's own suite tests that it provides a context of the same type and handles both events.

**Tenants and permissions.** Each MSW handler reads the tenant from the request path and the factories build data per tenant; one test asserts that switching tenant (a `tenant.switched` event from the shell context) refetches with the new tenant and shows no rows of the old one. Each role gets its own guard test: volunteer, coordinator, organiser, signed out, and a 403 from the API shown as the permission-denied state.

**What jsdom cannot show, routed to `react-e2e-testing`** (`../references/what-jsdom-cannot-test.md`):

| Thing | Here | Browser |
|---|---|---|
| The virtualised shifts table | The row component, the filters and the query, each alone; never by faking element sizes to make rows appear | Scrolling 20 000 rows, keyboard navigation through the grid |
| The staffing graph (canvas) | The data the graph receives, and the text table offered as its accessible alternative | Drawing, and a visual baseline |
| Composition of shell and remotes | Each remote against the contract above | The cross-remote journey and a remote failing to load |

**Telemetry edge.** The remotes report errors through the shell's telemetry; tests pass a recording telemetry object and assert `{ event: "remote.error", attributes: { remote: "crew" } }` after a child throws inside the error boundary. No spy on the app's own reporting module.

**Mutation.** One release job per app (`mutation.yml` called four times by the release workflow, each with its own `needs`); the `shifts` app has 2 140 mutants and takes about 40 minutes on a hosted runner, under the 350-minute limit. A waiver was asked once: `crew` ended at 1 702/1 711 (99.47%), WAIVER-NEEDED; the product owner reviewed the nine survivors (all in the graph's label formatter), declined the waiver and asked for the tests, which were written before the release.

**Scheduled runs.** Weekly (more often than the monthly default; `mutation_test_cadence: weekly`), changed files only, report only.

**Reports for approval:** eight per release (coverage and mutation for each app), with the test-support class, the generated contract types and each recorded mutant listed.
