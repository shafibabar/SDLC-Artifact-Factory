# Workflows: Nightly, Before a Release, After a Promotion

Self-contained. Copy when wiring the browser suite into a product's pipelines. `ci-pipeline` and `cd-pipeline` own the pipelines; this is the workflow this skill adds, the job the release workflow calls, and the smoke step a promotion runs.

**Not run on GitHub Actions.** Everything under `run-e2e-environment.sh` ran locally on macOS arm64; the workflow was only checked by `../scripts/validate-react-e2e-setup.sh`. Action versions and commits are the ones recorded on 2026-11-28 and 2026-11-29 by `go-e2e-test` and `react-component-testing`.

### `.github/workflows/react-e2e.yml`

```yaml
# Browser journeys in a throwaway kind cluster inside this job's own runner.
# Never on a pull request. It stores and uses no credential.
name: react-e2e
on:
  schedule:
    - cron: "37 2 * * *" # nightly, off the top of the hour; default branch only
  workflow_dispatch: # by hand
  workflow_call: # from the release workflow, before it publishes
    inputs:
      release:
        description: "The release run: Chromium, Firefox and WebKit"
        type: boolean
        default: false
permissions:
  contents: read
concurrency:
  group: react-e2e-${{ github.ref }}
  cancel-in-progress: false
jobs:
  e2e:
    runs-on: ubuntu-26.04
    timeout-minutes: 75
    steps:
      - uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1 # v7.0.1
      - uses: actions/setup-node@949feb2413d6458794dcd2491c4babbbce0c15c1 # v7.1.0
        with:
          node-version-file: .nvmrc
      - uses: Azure/setup-helm@2f5e7bc67f1f9972ab16657bb795f36d8f04de0e # v5.1.0
        with:
          version: v4.3.2 # runner images differ by a Helm major version
      - name: Install kind (pinned, checksum checked)
        run: |
          curl -fsSLo kind https://github.com/kubernetes-sigs/kind/releases/download/v0.33.0/kind-linux-amd64
          echo "$(curl -fsSL https://github.com/kubernetes-sigs/kind/releases/download/v0.33.0/kind-linux-amd64.sha256sum | cut -d' ' -f1)  kind" | sha256sum -c
          sudo install kind /usr/local/bin/kind
      - run: npm ci
      - name: Install browsers (Chromium; all three on the release run)
        run: npx --no-install playwright install --with-deps ${{ inputs.release && 'chromium firefox webkit' || 'chromium' }}
      - name: End to end (create, install, test, tear down)
        timeout-minutes: 60 # shorter than the job's, so the steps below still run
        env:
          E2E_RELEASE_RUN: ${{ inputs.release && '1' || '' }}
        run: ./e2e/run-e2e-environment.sh --config e2e/e2e.conf
      - name: Upload evidence, results, traces and the axe results
        if: ${{ always() }}
        timeout-minutes: 5
        uses: actions/upload-artifact@cf430e030ddbb5b0abf93d22962f4752f3646cd9 # v7.0.2
        with:
          name: react-e2e-evidence-${{ github.run_id }}-${{ github.run_attempt }}
          path: e2e-evidence/
          if-no-files-found: warn
          retention-days: 14
      - name: Delete the cluster if the script could not
        if: ${{ always() }}
        timeout-minutes: 5
        run: kind delete cluster --name "e2e-gh-${{ github.run_id }}-${{ github.run_attempt }}" --kubeconfig "$RUNNER_TEMP/e2e-backstop-kubeconfig"
```

## Before a release

A `release:` trigger fires when the release already exists, so a run started by it cannot stop the release. The suite runs inside the workflow that publishes, as a job the publishing job needs:

```text
jobs:
  react-e2e:
    uses: ./.github/workflows/react-e2e.yml
    with:
      release: true      # Chromium, Firefox and WebKit
    permissions:
      contents: read
  publish:
    needs: [react-e2e]   # a failed or cancelled browser suite means no release
    ...
```

The release run tests the release candidate's own images (`E2E_BUILD` may pull them by digest instead of building), not a rebuild.

## After a promotion: the read-only UI smoke

The deployment workflow (`cd-pipeline`) runs, after each promotion, against the environment it just changed:

```text
      - name: Read-only UI smoke against the promoted environment
        env:
          E2E_SMOKE_URL: https://<address of that environment>
        run: |
          npx --no-install playwright install --with-deps chromium
          ./e2e/run-react-e2e-suite.sh smoke
```

It refuses an address that is not `https`, refuses every selection but `smoke`, and aborts every request that is not GET or HEAD before it is sent. It signs nobody in and needs no data of its own. Not run against a deployed environment for this skill.

## Why each line is there

| Line | Reason |
|---|---|
| No `pull_request` | Product owner, 2026-11-30: browser journeys run nightly and before a release; component tests guard pull requests |
| `inputs.release` | Chromium on every run; Chromium, Firefox and WebKit on the release run |
| `permissions: contents: read`, no `secrets.` | Everything the suite touches is created inside the runner |
| kind by checksum, Helm pinned, `runs-on: ubuntu-26.04` | The environment script refuses a Helm major version it was not proven on |
| `npx playwright install --with-deps` | Browsers match the pinned package; caching them is not recommended by Playwright (restoring takes about as long as downloading) |
| Step timeout below the job's | The script tears down by itself; the two `always()` steps are the second layer |
| Upload with `if: always()` | `e2e-evidence/` holds the Playwright JSON, traces of retried tests, the axe results, `browser-target.json`, the verdicts and, after a failure, every Pod's log |

The `visual` selection starts Playwright's pinned container itself (`docker run` of `mcr.microsoft.com/playwright:v<version>-noble`, then removes it by name). The image took 3.6 GB on disk in the lab; on a hosted runner that is a pull on every run (unverified on Actions). A job-level `container:` is not used: the cluster's ports are on the runner's loopback, which a job container does not share (`--network` is not allowed in `container.options`).
