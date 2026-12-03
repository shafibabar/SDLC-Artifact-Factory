# Binding, Running, Reporting and Upkeep

Self-contained. Use when writing step definitions, running scenarios, deriving browser tests from the same criteria, reporting results, or tidying a grown suite. The Go code here was not compiled or run: confirm each call against the installed tool version. The Python setup was run (§ Python).

## Order of work

1. The approved feature file exists.
2. Write step definitions that drive the product through its public interface and assert on what a user or consumer observes.
3. Run: the scenarios fail for the expected reason (not "undefined").
4. Write the code until they pass.

Bind each scenario at the lowest layer that can prove it (`test-pyramid`); the test strategy records layer, trigger and selector. Every scenario starts from fresh state and runs alone and in any order. Technical detail (requests, queries, selectors) lives here, not in the Gherkin.

## Go: godog

Facts from godog's official documentation (v0.16.0; the API may change before 1.0.0):

- Run from a Go test with `go test`; the `godog` command is deprecated.
- **Without `Strict`, undefined and pending steps do not fail the suite.** Always set it.
- With no paths and no `features` directory nothing runs and the exit is success. Assert that features were found.
- The `events` format returns 0 even on failure; do not gate on it.
- Steps register with `Step`, `Given`, `When`, `Then`; the pattern is a regular expression.
- Scenario state travels in `context.Context`; hooks exist at suite, scenario and step level.
- `Randomize: -1` exposes state leaking between scenarios.

Layout for this plugin: `internal/test/bdd/` holds `bdd_test.go` and `steps_*.go` (the test-first hook exempts `internal/test/`). Run `go test -v ./internal/test/bdd/...`.

```go
func TestFeatures(t *testing.T) {
	suite := godog.TestSuite{
		ScenarioInitializer: InitializeScenario,
		Options: &godog.Options{
			Format:    "pretty",
			Paths:     []string{"../../../artifacts/<product>/implement/features"},
			Strict:    true,
			Randomize: -1,
			TestingT:  t,
		},
	}
	features, err := suite.RetrieveFeatures()
	if err != nil || len(features) == 0 {
		t.Fatalf("no feature files found: %v", err)
	}
	if suite.Run() != 0 {
		t.Fatal("feature scenarios failed")
	}
}
```

```go
type worldKey struct{}

func InitializeScenario(sc *godog.ScenarioContext) {
	sc.Before(func(ctx context.Context, _ *godog.Scenario) (context.Context, error) {
		return context.WithValue(ctx, worldKey{}, newWorld()), nil // fresh per scenario
	})
	sc.When(`^she cancels order (\d+)$`, sheCancelsOrder)
}
```

## Python: pytest-bdd

The product owner chose pytest-bdd, with checks that fail the build when a scenario did not really run (D048, 2026-11-26). Everything below was run in a throwaway environment on 2026-12-03 (Python 3.15.2): pytest-bdd 9.0.1, pytest 9.2.0, gherkin-official 43.1.0, pytest-cov 7.1.0. Other versions are unverified; re-prove the guard after any upgrade.

What pytest-bdd does on its own (proven): a missing step definition fails the scenario at run time (not at `--collect-only`); `scenarios()` errors when **every** bound file is empty; a run that collects nothing exits 5, and so does `-m AC-US-n.m` when no scenario carries the tag, but only if nothing else is selected. Each of these **passed silently, exit 0**: a feature file the module does not bind; one empty file among others; a scenario with no steps; an outline with no example rows (it runs once with the literal `<id>` text); two scenarios with one name in a file (one is dropped); an `@skip` tag; an `@xfail` scenario that fails; `pytest.skip()` or `pytest.xfail()` inside a step. Do not gate on `--generate-missing` (exit 0 even when steps are missing) or on `--cucumberjson` (a skipped scenario is absent; a missing step leaves the earlier steps `passed` and no `failed` status).

Setup, merged into the `pyproject.toml` that `python-makefile` owns, beside `python-unit-test`'s pinned tools and `strict = true`:

```toml
[dependency-groups]
dev = [
    # ...python-unit-test's pinned tools, then:
    "pytest-bdd==9.0.1",
    "gherkin-official==43.1.0",   # the guard imports it
]

[tool.pytest.ini_options]
markers = [
    "AC-US-4.1: Customer cancels before cooking starts",          # one line per criterion tag
    "AC-US-4.2: Cancelling is refused once cooking has started",
]
```

- **Strict markers, every tag registered.** With `strict = true` an unregistered `@AC-US-n.m` or `@wip` is a collection error (exit 2); without it, only a warning and exit 0. A registered `@xfail` scenario that passes fails (strict xfail). Register each criterion tag by hand from the criteria, so a mistyped tag fails.
- **Explicit binding of the whole folder.** Steps live in `tests/bdd/`: `test_features.py` holds `scenarios("../../artifacts/<product>/implement/features")` (relative to that module) and the step functions, which take state from a fresh per-scenario fixture.
- **The guard.** Copy `../templates/pytest-bdd-conftest.py` to `tests/bdd/conftest.py`. Before `-m`/`-k` deselection, so a filtered run is checked too, it fails the run (exit 1) on: no feature files; a feature or `Rule` with no scenarios; duplicate scenario names; a scenario with no steps; an outline with no example rows; `@skip`, `@skipif`, `@xfail` or `@wip`; any scenario not bound to a collected test. It also turns a scenario skipped or xfailed inside a step into a failure. Each was seen failing in the lab. It reads pytest-bdd's internal scenario registry, which is why the version is pinned.
- **Run** `pytest tests/bdd` for scenarios, `pytest tests/bdd -m "AC-US-4.2"` for one criterion. A run that does not collect `tests/bdd/` does not load the guard and is no BDD verdict.
- **Coverage** stays with `python-unit-test`'s gate: its one full `pytest tests` run with `--cov --cov-branch` includes the scenarios, lists `tests/bdd/conftest.py` as test support, and returns NO RESULT when the guard fails (proven). No coverage flags in settings.
- Unverified: `pytest-xdist`, ambiguous or overlapping step definitions, other Python versions.

## Browser journeys

Playwright does not run these feature files here. Must Have journeys are plain Playwright tests whose titles start with the same criterion id (`AC-US-n.m ...`); `react-e2e-testing` owns them. A `skip` or `fixme` test does not run, so it proves nothing; forbid `.only` on CI. The skill's script checks feature files only: browser coverage is checked by `react-e2e-testing`'s run check (`check-react-e2e-run.sh --must`).

## Reporting results

State the runner's own counts: passed, failed, undefined, pending, skipped, with the command, commit and date. "Written" is not "passing". A selector that matches zero scenarios fails the job. Flaky scenarios follow `test-pyramid`: one automatic retry at end-to-end only, quarantine with a deadline, and the criterion counts as unproven meanwhile.

## Living documentation

Adzic's term needs both halves:

1. The specifications are validated automatically against the real system on a regular cadence (feature files in the repository, run in CI; a stale scenario fails).
2. The validated result is rendered back as a readable document generated from that run, so nobody maintains it by hand.

Generate `artifacts/<product>/quality/test-reports/living-documentation.md` (artifact frontmatter; approved with the other test reports) from the runner's machine-readable results: grouped by feature and rule, each scenario with its criterion IDs, status, run date and commit; criteria with no running scenario listed as unproven. Which output format and generator to use is checked against the runner at build time. Never type statuses by hand, and until the report exists say that only half is in place.

## Suite upkeep

Treat the specifications like production code (Adzic): merge duplicated step definitions and overlapping scenarios, extract shared setup, and retire scenarios whose rule is gone (through the criteria, never by quiet deletion). One known-stale scenario costs trust in all of them.
