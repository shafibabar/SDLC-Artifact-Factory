# Screenshot Comparison on Named Pages

Self-contained. Read when a product asks for visual regression, names a page for it, or a screenshot test fails. Decision (product owner, 2026-11-30): off by default; a product names the pages that matter; those pages run with fixed data in Playwright's pinned container; the approved images are committed under `-snapshots/`; every update to them is reviewed. Run on 2026-11-30 with Playwright 1.65.1 and `mcr.microsoft.com/playwright:v1.65.1-noble`.

## Which pages

A page earns a screenshot only when a broken look is a real defect that no role, label or accessibility assertion would catch (a chart, a printed layout, a design-system drift between remotes), and its content can be fixed: seeded data, no clock, no run tag, no animation. Everything else is asserted through roles and text. Each named page is one spec under `e2e/visual/`; the validator fails `toHaveScreenshot` anywhere else.

## Where it renders

Rendering differs by operating system, browser build, fonts and hardware, so the comparison runs only in Playwright's own container image, pinned to the installed `@playwright/test` version (with any other version Playwright cannot find the browsers in it). `run-react-e2e-suite.sh visual` starts that container with `npx playwright run-server` inside it, connects with `connectOptions`, and passes `exposeNetwork: "<loopback>"` so the container's browser reaches the run's loopback addresses through the test runner's machine. It removes the container by name afterwards. The test runner itself may be macOS or Linux: the image path has no `{platform}` (`pathTemplate` in the configuration), so the approved image is the container's.

## What happened in the lab

| Step | Result |
|---|---|
| No approved image | The test failed: "A snapshot doesn't exist at …/catalogue.visual.spec.ts-snapshots/catalogue-visual-chromium.png, writing actual." (no retry: Playwright does not retry a missing snapshot) |
| The same page again | Passed |
| A 4 px letter-spacing change on the heading | Failed in both attempts: "721 pixels (ratio 0.01 of all image pixels) are different" |

## Updating an approved image

Never in the gate: the runner refuses `--update-snapshots` and the validator fails a workflow that has it. To change an image on purpose, run the visual selection once in the pinned container with the image deleted (the run writes the new image and fails), look at it, and commit it in a pull request that shows the old and new images; the reviewer approves the image, not only the code. A rubber-stamped update is worse than no comparison.

## Tolerance

Playwright's defaults (`threshold` 0.2 per pixel, no `maxDiffPixels`) held in the lab: the unchanged page passed in the container. Raise a tolerance only per page, with a reason in the spec; a tolerance that hides a real change is a defect.
