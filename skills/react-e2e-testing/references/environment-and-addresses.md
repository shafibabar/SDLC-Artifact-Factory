# The Environment and How Addresses Reach the Browser

Self-contained. Read when setting up or changing where the browser suite runs, when a run fails before a test starts, or when a remote or the API cannot be reached from the browser. Ran on 2026-11-30 with kind v0.33.0, Kubernetes v1.37.0, Helm v4.3.2, kubectl v1.36.1, Docker 29.9.3, Node 22.23.5, Playwright 1.65.1 and Module Federation runtime 2.9.4 on macOS arm64. Linux and GitHub Actions were not run.

## One environment for every stack

The browser suite runs in the **throwaway Kubernetes cluster (kind) that one run creates and deletes**, at every product size, lean included. Never Docker Compose (a second deployment description nothing keeps in step with the charts), never a lighter lean stand-in, never a shared, staging, production or tenant environment: journeys create and delete data.

`go-e2e-test` owns that environment and its one script, `run-e2e-environment.sh`. This skill carries an identical copy (`../scripts/run-e2e-environment.sh`; a test fails when the two differ). The script creates the cluster with its own kubeconfig file, installs every chart with Helm's `--wait`, waits for each rollout, writes the **run marker** (a ConfigMap holding the run id and each endpoint's loopback address), runs every line of `E2E_SUITES`, collects evidence when anything failed, and always deletes the cluster. The browser suite is one or more of those lines; with Go or Python services there is still one cluster and one script run.

Lab: one run built the images, created the cluster, installed three releases (API, remote, shell), ran the journeys, smoke and screenshot selections and deleted the cluster in a few minutes; a run with every lab selection took about 9 minutes.

## Where the browser is, and what it reaches

| Piece | Where | Address the browser uses |
|---|---|---|
| Browser (Chromium, Firefox, WebKit) | The machine running the script | |
| Browser for screenshots | Playwright's pinned container, connected with `connectOptions` and `exposeNetwork: "<loopback>"` | The same loopback addresses: requests go out through the test runner's machine |
| Shell, each remote, the API | Pods in the cluster, each a NodePort that kind publishes on a free port of `127.0.0.1` | `http://127.0.0.1:<port>` from the run marker |

Ports are chosen per run, so two runs on one machine do not collide, and a values file cannot hold them.

## The addresses reach the apps: runtime configuration

The shell must know the API's address and each remote's entry; the API and each remote must allow the shell's origin. All are runtime configuration (`react-dockerfile`: the same bundle ships everywhere; `config.js` is written from the container's environment when it starts). `run-react-e2e-suite.sh` reads the marker and applies `e2e/web-config.txt` (`<release>|<VARIABLE>=<value with {endpoint}>`) with `kubectl set env` through the run's kubeconfig, then waits for each rollout, before Playwright starts. Lab: the shell, the remote and the API each restarted once with the run's addresses.

What this means for the product's code:

- **Remotes are registered at runtime** from that configuration: `createInstance({ name, remotes: [{ name, entry, type }] })` then `loadRemote("<remote>/<exposed>")` (or `registerRemotes` on the build plugin's instance). `init` is marked "use with caution" in Module Federation's documentation. A remote URL baked into the bundle would need a rebuild per environment.
- **Three origins, so CORS.** Scheme, host and port make an origin: `127.0.0.1:A`, `:B` and `:C` are three. A manifest fetched with `fetch`, a remote entry loaded as an ES module with `import()` (as Module Federation does for `type: "module"`), and every API call are CORS requests. The API answers with the shell's exact origin and `Access-Control-Allow-Credentials: true` when cookies are sent (never `*` with credentials) and handles the preflight for `Content-Type: application/json`, `Authorization` and `traceparent`. A `remoteEntry.js` loaded through a classic `<script>` needs CORS only with a `crossorigin` attribute.
- **Cookies across the ports.** The three ports are one site (a site ignores the port), so a `SameSite=Lax` refresh cookie set by the API is sent on the shell's credentialed requests to it.

## Third-party edges

A call the product makes to a real third party (payment, e-mail, maps) is pointed at a stand-in in the end-to-end values file, never at the real service. A journey may fake exactly one kind of edge itself: a part of the product failing to arrive (the remote-failure journey, `page.route(...).abort`). It never fakes the product's own API; a list response the API returns carries the contract's `nextCursor`, and the journey that pages proves the app follows it.

## What this environment does not prove

State these in the report, each with the layer or environment that proves it, or as an open question:

- One node; no CDN, ingress, certificate or production domain unless a release installs one: the origins are loopback ports, not the production hosts.
- Test-only identity and empty databases: nothing about real data volumes or performance.
- Rendering on one machine per browser engine, not every device; the screenshot comparison covers named pages in Chromium in the pinned container only.
- What jsdom cannot test and is therefore checked here (`./accessibility-scan.md`, last section) is checked only on the pages the journeys visit.
