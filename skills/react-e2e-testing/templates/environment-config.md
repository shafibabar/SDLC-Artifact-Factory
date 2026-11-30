# Environment Configuration for the Browser Suite

Self-contained. Copy when setting up where the browser suite runs. The environment is the throwaway kind cluster that `go-e2e-test`'s environment script creates for one run and deletes at its end; this skill carries its own identical copy (`../scripts/run-e2e-environment.sh`). Ran on 2026-11-30 with kind v0.33.0, Kubernetes v1.37.0, Helm v4.3.2, kubectl v1.36.1, Docker 29.9.3 on macOS arm64. A product with Go or Python services has one `e2e.conf`, owned with those suites, and the browser lines are added to its `E2E_SUITES`.

### `e2e/e2e.conf`

```bash
# e2e/e2e.conf: read by e2e/run-e2e-environment.sh (the environment script go-e2e-test owns)
E2E_NODE_IMAGE="kindest/node:v1.37.0@sha256:a1ed56cfb0e7b93589bdf97c8cd566405a265939e3620fc4f5de89adff580ae5"
E2E_NAMESPACE="puzzle-library"
E2E_BUILD="npm run build && docker build -t puzzle-library:e2e ."
E2E_IMAGES="puzzle-library:e2e"
# <release>|<chart dir>|<values file>, dependencies first
E2E_RELEASES="
api|chart|e2e/values/api.yaml
catalogue|chart|e2e/values/catalogue.yaml
shell|chart|e2e/values/shell.yaml
"
# <name>|<nodePort>: each is published on a free port of 127.0.0.1
E2E_ENDPOINTS="
api|30080
catalogue|30081
web|30082
"
E2E_SMOKE_ENDPOINT="web"
# One line per selection. The release workflow sets E2E_RELEASE_RUN=1 in the environment:
# the journeys then run in Chromium, Firefox and WebKit.
E2E_SUITES="
./e2e/run-react-e2e-suite.sh journeys
./e2e/run-react-e2e-suite.sh smoke
./e2e/run-react-e2e-suite.sh visual
"
```

`E2E_RELEASES` lists every chart the deployment plan names: the API, every remote and the shell, dependencies first. Each is the product's real chart; the values file changes only what `environment-config` lets environments differ in.

### `e2e/values/api.yaml`

```yaml
nodePort: 30080
env:
  APP: api
  TEST_USER: librarian
  TEST_PASSWORD: e2e-only-not-a-secret
```

### `e2e/values/catalogue.yaml`

```yaml
nodePort: 30081
env:
  APP: web
  ROOT: /app/remote
```

### `e2e/values/shell.yaml`

```yaml
nodePort: 30082
env:
  APP: web
  ROOT: /app/shell
```

## The run's addresses reach the browser

The browser runs on the machine that runs the script (or in Playwright's container for the `visual` selection) and reaches each app at `127.0.0.1:<port>`. The environment script picks those ports per run, so a values file cannot hold them. `run-react-e2e-suite.sh` reads them from the run marker and puts them into the apps' runtime configuration before Playwright starts:

### `e2e/web-config.txt`

```text
# <release>|<variable>=<value>; {name} is replaced by the run's address of endpoint <name>.
# Applied by run-react-e2e-suite.sh with the run's kubeconfig after the marker check.
shell|API_BASE_URL=http://{api}
shell|CATALOGUE_ENTRY=http://{catalogue}/remoteEntry.js
api|ALLOWED_ORIGINS=http://{web}
catalogue|ALLOWED_ORIGINS=http://{web}
```

| Line | Why |
|---|---|
| `shell\|API_BASE_URL` | The shell writes `config.js` from its environment when the container starts (`react-dockerfile`'s runtime configuration). The bundle is the one that ships |
| `shell\|CATALOGUE_ENTRY` | The shell registers its remotes at runtime from that configuration (Module Federation `createInstance` with `remotes`, then `loadRemote`) |
| `api\|ALLOWED_ORIGINS` | The shell, the remote and the API are three origins (scheme, host and port), so the API answers CORS for the shell's exact origin; a credentialed request never gets `*` |
| `catalogue\|ALLOWED_ORIGINS` | The remote's entry is an ES module loaded with `import()`, which is a CORS request too |

`kubectl set env` restarts each Deployment; the runner waits for its rollout. Lab: the three restarts and rollouts took a few seconds per run.
