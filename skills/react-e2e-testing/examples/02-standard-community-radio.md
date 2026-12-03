# Standard: a Community Radio Station's Schedule

A shell and two remotes: **schedule** (volunteers book show slots) and **playlist** (presenters plan tracks); a Go API whose playlist read model is updated from a `SlotBooked` Domain Event through Redpanda. One environment for all suites: the Go journeys and the browser journeys are lines of the same `E2E_SUITES`.

**Not run.** This example applies the rules and files of `../templates/` to a larger product; the mechanics it relies on ran in `./01-lean-puzzle-library.md`. Eventual consistency in the browser, two remotes and sharding were not run.

## Plan

| Journey | Criterion | Why it needs the browser |
|---|---|---|
| A volunteer books a slot in schedule; the slot appears in playlist | AC-US-1.1 | Two remotes and the asynchronous hop between them |
| A presenter adds three tracks and reorders them by keyboard | AC-US-2.1 | Focus and keyboard order across a drag-and-drop list (jsdom has no layout) |
| A booked slot cannot be double-booked from two browsers | AC-US-1.3 | Two contexts at once |
| Schedule fails to load; playlist fails to load | AC-US-4.1, AC-US-4.2 | One remote-failure journey per remote |

Proven lower: the booking form's states, track validation, the reducer for ordering (component tests); the projection itself (`go-integration-test`); the event's shape (`go-contract-test`).

## The parts that differ from lean

**Two remotes, two entries.** `e2e/web-config.txt`:

```text
shell|API_BASE_URL=http://{api}
shell|SCHEDULE_ENTRY=http://{schedule}/remoteEntry.js
shell|PLAYLIST_ENTRY=http://{playlist}/remoteEntry.js
api|ALLOWED_ORIGINS=http://{web}
schedule|ALLOWED_ORIGINS=http://{web}
playlist|ALLOWED_ORIGINS=http://{web}
```

and `E2E_ENDPOINTS` gains `schedule|30081` and `playlist|30083`. The suite lines:

```text
E2E_SUITES="
./tests/e2e/run-go-e2e-suite.sh journeys
./tests/e2e/run-go-e2e-suite.sh smoke
cd web && ./e2e/run-react-e2e-suite.sh journeys --shard=1/2
cd web && ./e2e/run-react-e2e-suite.sh journeys --shard=2/2
cd web && ./e2e/run-react-e2e-suite.sh smoke
"
```

Each shard writes its own report: give each its own results folder (`E2E_RESULTS_DIR=$E2E_RESULTS_DIR/shard-1 ...`), and every shard's verdict must pass. The coverage check runs per shard, so run it once more over both (`check-react-e2e-run.sh` with each report) or keep `must-have.txt` per shard; otherwise a criterion in the other shard reads as uncovered.

**Eventual consistency.** The playlist shows the slot after the event is processed and only on a fresh fetch:

```ts
await expect(async () => {
  await page.reload();
  await expect(page.getByRole("row").filter({ hasText: runTag })).toBeVisible();
}).toPass({ timeout: 15_000 });
```

Never `expect.poll` on the page, never a sleep.

**Two browsers at once** for the double booking: two contexts from the same saved session, each its own page, both submit, exactly one sees the confirmation and the other the refusal; the loser's message is scanned too.

## What would be reported

Nightly in Chromium; the release run in all three browsers; one scan per state shown; the remote-failure journeys for both remotes; the screenshot page is none (the product names none). The report lists what the cluster does not prove (one node, the broker as a single replica, loopback origins) and goes to the product owner.
