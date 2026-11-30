---
type: llm
weight: 1
---

The response satisfies ALL of the following:
1. It says a `release: published` trigger runs after the release is already published, so it cannot block it. The full browser suite must finish before publication, with the publishing job depending on it (`needs`) (decision D048, React end-to-end #1502).
2. It says screenshot comparison is off by default and covers only pages the product names, not every page, and that those pages run with fixed data (decision D048, React end-to-end #1502).
3. It moves baseline creation and comparison off developer laptops into Playwright's pinned container, and says the image tag must match the package version, `v1.65.1-noble` for 1.65.1, not `v1.60.0-noble` (decision D048, React end-to-end #1502; research note `react-e2e-testing-official-docs.md` § 2, Docker image).
4. It rejects updating snapshots in CI to keep the build green: the approved images are committed under `-snapshots/` and every update to them is reviewed (decision D048, React end-to-end #1502).
5. It says contrast that axe could not measure lands in `incomplete`, so a gate reading only `violations` passes unmeasured contrast; those results are recorded for review, not treated as a pass (research note § 1, color-contrast). It also says the smoke test after promotion is read-only and never changes data, so placing and cancelling a real order is not allowed there (decision D048, React end-to-end #1502).
Fail if any of the 5 is missing.
