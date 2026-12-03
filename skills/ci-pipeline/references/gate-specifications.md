# CI Pipeline — Gate Specifications Reference

This file is the companion to `../SKILL.md`. It contains the
full workflow YAML, caller workflow pattern, React variant, caching mechanics,
and the worked compliance-platform example. Load this file when producing or
reviewing actual workflow files; the SKILL.md body carries decision-shaping
guidance, this file carries the implementation templates.

---

## Caller Workflow Pattern

Every service owns exactly one caller workflow. It is deliberately boring — it
names the service and delegates everything to the reusable workflow:

```yaml
# .github/workflows/estate-scanner-ci.yml
name: estate-scanner CI
on:
  pull_request:
    paths: ["services/estate-scanner/**"]
  push:
    branches: [main]
    paths: ["services/estate-scanner/**"]

jobs:
  ci:
    uses: ./.github/workflows/reusable-go-ci.yml
    with:
      service: estate-scanner
      working-directory: services/estate-scanner
    permissions:
      contents: read
      packages: write
      id-token: write   # Cosign keyless signing via GitHub OIDC
```

Path filters scope each service's pipeline to its own Bounded Context. A PR
touching only `services/entity-extractor/**` does not trigger `estate-scanner`'s
gates.

---

## Reusable Go Workflow — Full YAML

```yaml
# .github/workflows/reusable-go-ci.yml
name: reusable-go-ci
on:
  workflow_call:
    inputs:
      service:            { required: true, type: string }
      working-directory:  { required: true, type: string }

concurrency:
  group: ci-${{ inputs.service }}-${{ github.ref }}
  cancel-in-progress: true          # a newer push supersedes the running build

permissions: {}                     # default deny; jobs opt in below

jobs:
  gates:
    runs-on: ubuntu-latest
    permissions:
      contents: read
    defaults:
      run: { working-directory: ${{ inputs.working-directory }} }
    steps:
      - uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1 # v7.0.1
      - uses: actions/setup-go@d8cbb8045d7f43706b9177cceb36c1f91a6644d5 # v7.1.0
        with:
          go-version-file: ${{ inputs.working-directory }}/go.mod
          cache: true               # caches Go modules + build cache keyed on go.sum
      - name: Install gate tooling
        run: |
          go install golang.org/x/vuln/cmd/govulncheck@latest
          go install github.com/golangci/golangci-lint/cmd/golangci-lint@v1.61.0
          go install github.com/rillig/gobco@v1.3.4   # branch coverage (D048 A); pinned as in go-unit-test
      - name: Run all engineer gates
        run: make ci                # tidy, generate, vet, lint, arch, vuln, cover (100% lines and branches) — one command

  image:
    needs: gates
    if: github.ref == 'refs/heads/main'   # PRs stop at gates; only main publishes
    runs-on: ubuntu-latest
    permissions:
      contents: write              # for github-script release creation (deploy-freq)
      packages: write              # push to ghcr.io
      id-token: write              # OIDC token for Cosign keyless
    steps:
      - uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1 # v7.0.1
      - uses: docker/login-action@v3 # pin by SHA: full commit SHA of the release used, version in this comment
        with:
          registry: ghcr.io
          username: ${{ github.actor }}
          password: ${{ secrets.GITHUB_TOKEN }}
      - name: Build and push by digest
        id: push
        uses: docker/build-push-action@v6 # pin by SHA: full commit SHA of the release used, version in this comment
        with:
          context: ${{ inputs.working-directory }}
          push: true
          tags: ghcr.io/${{ github.repository }}/${{ inputs.service }}:${{ github.sha }}
          labels: |
            org.opencontainers.image.source=${{ github.server_url }}/${{ github.repository }}
            org.opencontainers.image.revision=${{ github.sha }}
      - name: Trivy scan (fail on HIGH/CRITICAL)
        uses: aquasecurity/trivy-action@0.28.0 # pin by SHA: full commit SHA of the release used, version in this comment
        with:
          image-ref: ghcr.io/${{ github.repository }}/${{ inputs.service }}@${{ steps.push.outputs.digest }}
          severity: HIGH,CRITICAL
          exit-code: "1"
      - name: Cosign sign (keyless)
        run: cosign sign --yes ghcr.io/${{ github.repository }}/${{ inputs.service }}@${{ steps.push.outputs.digest }}
      - name: Emit deployment-frequency event
        if: success()
        uses: actions/github-script@v7 # pin by SHA: full commit SHA of the release used, version in this comment
        with:
          script: |
            await github.rest.repos.createRelease({
              owner: context.repo.owner,
              repo: context.repo.repo,
              tag_name: `deploy-freq-${{ inputs.service }}-${Date.now()}`,
              name: `[deploy-freq] ${{ inputs.service }} @ ${context.sha.substring(0,7)}`,
              body: `service=${{ inputs.service }} sha=${context.sha} ts=${new Date().toISOString()}`,
              draft: false,
              prerelease: true
            });
```

---

## Reusable React Workflow — Full YAML

Every `uses:` line is pinned by its full commit SHA with the version in a comment (GitHub's security hardening guidance: a tag can be moved). The SHAs shown are the ones the rebuilt testing skills recorded; a line marked `# pin by SHA` still needs its SHA looked up from the action's release, never guessed.

The React workflow is the same shape: `actions/setup-node` with `cache: npm`,
`npm ci && npm run ci`, then the identical image/scan/sign/push/deploy-freq tail.

```yaml
# .github/workflows/reusable-react-ci.yml
name: reusable-react-ci
on:
  workflow_call:
    inputs:
      service:            { required: true, type: string }
      working-directory:  { required: true, type: string }

concurrency:
  group: ci-${{ inputs.service }}-${{ github.ref }}
  cancel-in-progress: true

permissions: {}

jobs:
  gates:
    runs-on: ubuntu-latest
    permissions:
      contents: read
    defaults:
      run: { working-directory: ${{ inputs.working-directory }} }
    steps:
      - uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1 # v7.0.1
      - uses: actions/setup-node@949feb2413d6458794dcd2491c4babbbce0c15c1 # v7.1.0
        with:
          node-version-file: ${{ inputs.working-directory }}/.nvmrc
          cache: npm
          cache-dependency-path: ${{ inputs.working-directory }}/package-lock.json
      - name: Install dependencies
        run: npm ci                 # never npm install — lockfile must be honoured
      - name: Run all engineer gates
        run: npm run ci             # lint, type-check, unit tests, coverage, audit

  image:
    needs: gates
    if: github.ref == 'refs/heads/main'
    runs-on: ubuntu-latest
    permissions:
      contents: write
      packages: write
      id-token: write
    steps:
      - uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1 # v7.0.1
      - uses: docker/login-action@v3 # pin by SHA: full commit SHA of the release used, version in this comment
        with:
          registry: ghcr.io
          username: ${{ github.actor }}
          password: ${{ secrets.GITHUB_TOKEN }}
      - name: Build and push by digest
        id: push
        uses: docker/build-push-action@v6 # pin by SHA: full commit SHA of the release used, version in this comment
        with:
          context: ${{ inputs.working-directory }}
          push: true
          tags: ghcr.io/${{ github.repository }}/${{ inputs.service }}:${{ github.sha }}
          labels: |
            org.opencontainers.image.source=${{ github.server_url }}/${{ github.repository }}
            org.opencontainers.image.revision=${{ github.sha }}
      - name: Trivy scan (fail on HIGH/CRITICAL)
        uses: aquasecurity/trivy-action@0.28.0 # pin by SHA: full commit SHA of the release used, version in this comment
        with:
          image-ref: ghcr.io/${{ github.repository }}/${{ inputs.service }}@${{ steps.push.outputs.digest }}
          severity: HIGH,CRITICAL
          exit-code: "1"
      - name: Cosign sign (keyless)
        run: cosign sign --yes ghcr.io/${{ github.repository }}/${{ inputs.service }}@${{ steps.push.outputs.digest }}
      - name: Emit deployment-frequency event
        if: success()
        uses: actions/github-script@v7 # pin by SHA: full commit SHA of the release used, version in this comment
        with:
          script: |
            await github.rest.repos.createRelease({
              owner: context.repo.owner,
              repo: context.repo.repo,
              tag_name: `deploy-freq-${{ inputs.service }}-${Date.now()}`,
              name: `[deploy-freq] ${{ inputs.service }} @ ${context.sha.substring(0,7)}`,
              body: `service=${{ inputs.service }} sha=${context.sha} ts=${new Date().toISOString()}`,
              draft: false,
              prerelease: true
            });
```

---

## Nightly Suites Workflow

Nightly suites run **only in the throwaway kind cluster** each run creates and deletes, never staging or any shared environment (D048). The pipeline neither creates the cluster nor installs charts itself: it calls the testing skills' own runner through `make e2e` (`go-e2e-test`, `python-e2e-test`, `react-e2e-testing`), which creates the cluster, installs the product from its own `e2e.conf`, waits for it, tests and tears down. The full job, with its evidence upload and backstop delete, is `go-e2e-test`'s `templates/workflows.md`; the shape is:

```yaml
# .github/workflows/nightly-suites.yml
name: nightly-suites
on:
  schedule:
    - cron: '17 2 * * *'   # nightly, off the top of the hour; default branch only
  workflow_dispatch:

permissions:
  contents: read

jobs:
  e2e:
    runs-on: ubuntu-26.04
    timeout-minutes: 60
    permissions:
      contents: read
      issues: write          # the failure issue only
    steps:
      - uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1 # v7.0.1
      - uses: actions/setup-go@d8cbb8045d7f43706b9177cceb36c1f91a6644d5 # v7.1.0
        with:
          go-version-file: go.mod
      - uses: Azure/setup-helm@2f5e7bc67f1f9972ab16657bb795f36d8f04de0e # v5.1.0
        with:
          version: v4.3.2
      - name: Install kind (pinned)
        run: go install sigs.k8s.io/kind@v0.33.0
      - name: End-to-end (create the throwaway cluster, install, test, tear down)
        timeout-minutes: 45
        run: make e2e
      - name: Open issue on failure
        if: failure()
        uses: actions/github-script@v7 # pin by SHA: full commit SHA of the release used, version in this comment
        with:
          script: |
            await github.rest.issues.create({
              owner: context.repo.owner,
              repo: context.repo.repo,
              title: `[nightly] e2e failure ${new Date().toISOString().slice(0,10)}`,
              body: `Nightly e2e suite failed. See run: ${context.serverUrl}/${context.repo.owner}/${context.repo.repo}/actions/runs/${context.runId}`,
              labels: ['nightly-failure', 'blocks-promotion']
            });
```

Load and chaos follow the same rule: the nightly load check is indicative only and runs in the throwaway cluster (`go-load-test`); a load verdict runs only in a designated environment the product owner approved; load or chaos against any other system needs the product owner's signed impact statement each time (`go-chaos-test`).

Nightly failures open a GitHub issue with `blocks-promotion` label — the `cd-pipeline`'s promotion check reads this label before advancing to the next environment.

---

## Caching Mechanics

| Language | Cache mechanism | Key | Warm build time |
|---|---|---|---|
| Go | `actions/setup-go` (v7.1.0, pinned by SHA) `cache: true` | `go.sum` hash | ≤ 90 seconds for a typical microservice |
| npm | `actions/setup-node` (v7.1.0, pinned by SHA) `cache: npm` | `package-lock.json` hash | ≤ 60 seconds for a typical React app |
| Docker layers | BuildKit cache mounts in Dockerfile | Layer order (base → deps → code) | Builder step is the expensive part; order layers with least-changing last |

**Concurrency groups** cancel superseded runs — no paying for a build of a commit that was already force-pushed over. The group key `ci-<service>-<ref>` means two simultaneous PRs to the same service each get their own group and do not cancel each other.

**Frugality note:** All tooling is open-source (Trivy, Cosign, golangci-lint, govulncheck) running on the GitHub Actions free tier. No paid CI products.

---

## Worked Example — Compliance Platform

The product's three Go services (estate-scanner, entity-extractor, compliance-engine) plus the React compliance dashboard each get a five-line caller workflow pointing at the shared reusable workflow.

**Caller count:** 4 files (one per service/frontend)
**Reusable workflow count:** 2 files (reusable-go-ci.yml, reusable-react-ci.yml)
**Nightly:** 1 file (nightly-suites.yml)
**Total:** 7 workflow files serve the entire product

**Path-filtered gate behaviour:**
- PR touching only `services/entity-extractor/**` → only entity-extractor gates run
- PR touching `services/estate-scanner/**` AND `services/compliance-engine/**` → both gates run in parallel (independent concurrency groups)
- Merge to `main` touching any service → that service's gates + image/scan/sign/push + deploy-freq event

**Promotion chain:** The signed digests — never tags — produced here are what `cd-pipeline` promotes through dev → staging → per-tenant production. The deploy-freq release events produced here are what `dora-metrics` counts as Deployment Frequency events.

---

## Deployment Frequency Event

The `Emit deployment-frequency event` step in the `image` job of both reusable workflows above runs after a successful push. GitHub Release events are queryable via the API and carry a timestamp, service name, and SHA — exactly the data `dora-metrics` needs. Alternative: post to a lightweight counter endpoint (`curl -sf -X POST $DEPLOY_FREQ_ENDPOINT`) if a release-event-per-deploy volume is a concern.

---

## Deployment Frequency Query

The GitHub Releases API surfaces deploy-freq events for DORA computation:

```bash
# Count deploy-freq events for estate-scanner in the last 30 days
gh api repos/:owner/:repo/releases --paginate \
  --jq '[.[] | select(.name | startswith("[deploy-freq] estate-scanner")) |
         select(.created_at > (now - 2592000 | todate))] | length'
```

The `dora-metrics` skill queries this endpoint per service and aggregates across the fleet. No external counter service required — GitHub Releases is the source of truth.

---

## Concourse CI Alternative — Pipeline Structure

When `sdlc-config.json` sets `ci_cd: concourse`, the platform-engineer maps the
same gate sequence to Concourse primitives:

```yaml
# ci/pipeline.yml (applied via: fly -t <target> set-pipeline -p estate-scanner -c ci/pipeline.yml)
resources:
  - name: source
    type: git
    source:
      uri: https://github.com/org/repo.git
      branch: main
      paths: [services/estate-scanner]

  - name: image
    type: registry-image
    source:
      repository: ghcr.io/org/estate-scanner
      username: ((github-actor))
      password: ((github-token))

jobs:
  - name: unit-tests
    plan:
      - get: source
        trigger: true
      - task: make-ci
        config:
          platform: linux
          image_resource:
            type: registry-image
            source: { repository: golang, tag: "1.23" }
          inputs:  [{ name: source }]
          run:
            path: sh
            args: ["-c", "cd source/services/estate-scanner && make ci"]

  - name: build-and-scan
    plan:
      - get: source
        passed: [unit-tests]
        trigger: true
      - task: trivy-scan
        # ... image build, trivy, cosign, push steps
      - put: image
        params:
          image: built-image/image.tar
```

The `passed: [unit-tests]` constraint on the `build-and-scan` job implements the same gate ordering as GitHub Actions' `needs: gates` — without any explicit trigger in the upstream job. The Andon Cord, trunk-based development policy, commit-stage time budget, and deployment-frequency counter requirements are unchanged; only the YAML format and execution model differ.
