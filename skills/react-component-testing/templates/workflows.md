# Workflows: Pull Request, Mutation, Release

Self-contained. Copy when wiring the React app's tests into GitHub Actions. `ci-pipeline` and `cd-pipeline` own the pipelines; these are the jobs this skill needs. The validator accepted all three; the release step's shell (including the recheck path) and the npm scripts they call were run locally on 2026-11-29. **Not run on GitHub Actions.** `actions/checkout` and `actions/upload-artifact` carry the commits recorded by `go-e2e-test` on 2026-11-28 (v7.0.1, v7.0.2); `actions/setup-node` v7.1.0 (released 2026-10-08) carries the commit its tag pointed to on 2026-11-29.

## Pull request: tests and the coverage verdict

### `.github/workflows/react-ci.yml`

```yaml
# Pull-request gate for the React app (react-component-testing): type check, every
# component test, and the 100% line and branch coverage verdict. Mutation is not here.
name: react-ci
on:
  pull_request:
  push:
    branches: [main]
permissions:
  contents: read
jobs:
  test:
    runs-on: ubuntu-26.04
    timeout-minutes: 20
    steps:
      - uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1 # v7.0.1
      - uses: actions/setup-node@949feb2413d6458794dcd2491c4babbbce0c15c1 # v7.1.0
        with:
          node-version-file: .nvmrc
          cache: npm
      - run: npm ci
      - run: npm run typecheck
      - name: Component tests and the coverage verdict (CI=true fails on missing or obsolete snapshots)
        run: npm run coverage
      - name: Keep the evidence
        if: ${{ always() }}
        uses: actions/upload-artifact@cf430e030ddbb5b0abf93d22962f4752f3646cd9 # v7.0.2
        with:
          name: coverage-${{ github.run_id }}-${{ github.run_attempt }}
          path: coverage/
          if-no-files-found: warn
          retention-days: 30
```

## Mutation: the release run and the scheduled run

### `.github/workflows/mutation.yml`

```yaml
# Mutation testing (react-component-testing). The release workflow calls this one as a
# job its publish job needs, so a release waits for the full run and a failure stops it.
# Scheduled runs cover files changed since the last release and report only.
# Never triggered by `release:`: that event fires after the release is published.
name: mutation
on:
  schedule:
    - cron: "17 4 1 * *" # monthly, the default; a product may run more often, never less
  workflow_dispatch:
    inputs:
      scope:
        description: "changed (since the last release tag) or full"
        type: choice
        options: [changed, full]
        default: changed
  workflow_call:
    inputs:
      scope:
        description: "full: the release run"
        type: string
        default: full
permissions:
  contents: read
concurrency:
  group: mutation-${{ github.ref }}
  cancel-in-progress: false
jobs:
  mutation:
    runs-on: ubuntu-26.04
    timeout-minutes: 350 # under GitHub-hosted runners' 6-hour job limit
    steps:
      - uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1 # v7.0.1
        with:
          fetch-depth: 0 # the scheduled run diffs against the last release tag
      - uses: actions/setup-node@949feb2413d6458794dcd2491c4babbbce0c15c1 # v7.1.0
        with:
          node-version-file: .nvmrc
          cache: npm
      - run: npm ci
      - name: Whole app, judged as a release run (blocks)
        if: ${{ inputs.scope == 'full' }}
        run: |
          set +e
          npm run mutation > mutation-verdict.txt 2>&1
          code=$?
          cat mutation-verdict.txt
          recheck=$(grep -o 'npx stryker run stryker.recheck.config.json --mutate "[^"]*"' mutation-verdict.txt)
          if [ -n "$recheck" ]; then
            eval "$recheck" || exit 2
            bash scripts/check-react-mutation.sh --mode release --recheck reports/mutation/recheck.json
            code=$?
          fi
          exit $code
      - name: Files changed since the last release (report only)
        if: ${{ inputs.scope != 'full' }}
        run: |
          base=$(git describe --tags --abbrev=0)
          export MUTATE=$(git diff --name-only "$base" -- src | grep -E '\.(ts|tsx)$' | grep -v -E '\.test\.|^src/test/|\.d\.ts$' | paste -s -d, -)
          if [ -z "$MUTATE" ]; then echo "No product file changed since $base"; exit 0; fi
          npm run mutation:scheduled
      - name: Upload the run
        if: ${{ always() }}
        uses: actions/upload-artifact@cf430e030ddbb5b0abf93d22962f4752f3646cd9 # v7.0.2
        with:
          name: mutation-${{ github.run_id }}-${{ github.run_attempt }}
          path: |
            reports/mutation/
            mutation-verdict.txt
          if-no-files-found: warn
          retention-days: 30
```

## In the publishing workflow

### `.github/workflows/release.yml`

```yaml
# The mutation lines of the publishing workflow (ci-pipeline and cd-pipeline own the rest).
name: release
on:
  push:
    tags: ["v*"]
permissions:
  contents: read
jobs:
  mutation:
    uses: ./.github/workflows/mutation.yml
    with:
      scope: full
    permissions:
      contents: read
  publish:
    needs: [mutation] # a failed, waiver-needed or cancelled mutation run means no release
    runs-on: ubuntu-26.04
    permissions:
      contents: write
    steps:
      - run: echo "publish here"
```

## Why each line is there

| Line | Reason |
|---|---|
| No `release:` trigger | `release: published` fires after the release exists and cannot stop it |
| `workflow_call` and `needs: [mutation]` | The full run finishes before publication; anything but PASS (or a waived result) means no release |
| `schedule` monthly | The default between releases; a product may run more often (`mutation_test_cadence`, `sdlc-config-management`), never less |
| The recheck block | Timed-out mutants are rerun with a 60 s limit before the verdict; the checker prints the exact command |
| `paste -s -d, -` | Joins changed files for `--mutate`; works with GNU and BSD `paste` |
| `node-version-file: .nvmrc` | Node 22, as pinned |
| `npm ci` | The lockfile's exact versions |
| `CI` set by GitHub | Vitest then fails on missing and obsolete snapshots |
| `timeout-minutes: 350` | Under the six-hour hosted limit; a longer app splits the job or uses a self-hosted runner |

## Not verified

- Any of this on GitHub's runners (Linux).
- The changed-files step needs a release tag; with none, `git describe` fails and the step fails.
