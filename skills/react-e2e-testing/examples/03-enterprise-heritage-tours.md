# Enterprise: Lighthouse Heritage Tours for Several Trusts

A booking product used by several heritage trusts (tenants), each with its own lighthouses and staff. A shell; remotes for **tours**, **tickets** and **trust admin**; Go and Python services; single sign-on through the trusts' identity provider in production, a test identity provider in the cluster. Releases go through a release workflow; deployments are promoted from test to production by `cd-pipeline`.

**Not run.** This example applies the rules and files of `../templates/` to the hardest case; the mechanics it relies on ran in `./01-lean-puzzle-library.md`. Tenant isolation in the browser, the identity provider stand-in, the release workflow and a deployed smoke were not run.

## Plan

| Journey | Criterion | Why it needs the browser |
|---|---|---|
| A visitor books a tour and receives a ticket | AC-US-1.1 | tours → tickets remotes, payment stand-in |
| Trust A's admin cannot see Trust B's bookings, in the UI or by changing the address | AC-US-7.1 | Tenant isolation at the composed app, two signed-in sessions |
| A staff member's permissions hide the refund action | AC-US-7.3 | The shell's context reaching a remote |
| Each remote fails to load | AC-US-9.1–9.3 | One remote-failure journey per remote |
| The ticket page matches its approved image | (named page) | The printed ticket is what a visitor brings to the door |

## The parts that differ

**Sign-in per tenant.** One `setup` project signs in once per test identity (Trust A admin, Trust B admin, Trust A staff) against the test identity provider installed as a release in the cluster, and saves one session file each under `e2e/.auth/` (all git-ignored). Journeys choose the file with `test.use({ storageState: "e2e/.auth/trust-a-admin.json" })`. Never a production identity, never a token copied by hand (`secrets-management`).

**Tenant data.** Every record carries the run tag and the tenant; the isolation journey creates a booking as Trust B through the `api` fixture, then signs in as Trust A and asserts it is absent from the list **and** that opening its address directly shows the not-found page, with a scan there.

**A quarantined test.** The keyboard journey through the seat map flaked twice in a week in WebKit. The change that quarantines it adds one line and opens the issue:

```text
AC-US-1.4 a visitor chooses a seat by keyboard | https://<tracker>/issues/412 | 2026-12-14
```

AC-US-1.4 is reported `UNCOVERED (quarantined: unproven until restored)` in every run until the line is removed; the quarantine selection runs it nightly without blocking. On 2026-12-15 every selection fails (`EXPIRED`) unless the test is restored or deleted with a record.

**The release gate.** The release workflow calls `react-e2e.yml` with `release: true` (Chromium, Firefox, WebKit) beside the Go and Python suites, and `publish` declares `needs: [go-e2e, python-e2e, react-e2e]`. A failed or cancelled browser suite means no release.

**After each promotion.** `cd-pipeline` runs `E2E_SMOKE_URL=https://tours.<trust domain> ./e2e/run-react-e2e-suite.sh smoke` against the promoted environment: the shell and each remote load, the public tour list shows, every checkpoint is scanned, and every request that is not GET or HEAD is refused before it is sent. It signs nobody in, so no tenant's data is read.

**Accessibility exclusion.** The payment stand-in is a third-party widget in production; its iframe's `target-size` finding on the card-number field is listed once with the reason and the product owner's approval and date. It covers that rule on that element only.

## What would be reported

Per run: the journeys per browser, the isolation result, the quarantined test and what it leaves unproven, each `NEEDS-REVIEW` contrast finding with the manual result, the excluded finding, the screenshot result, and what the cluster does not prove (one node, the test identity provider instead of the trusts' own, loopback origins). The product owner approves the report before the release.
