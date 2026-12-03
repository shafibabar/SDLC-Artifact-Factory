"""BDD guard: fail the run when a scenario did not really run.

Copy to tests/bdd/conftest.py and replace <product>. Proven on pytest-bdd 9.0.1,
pytest 9.2.0, gherkin-official 43.1.0 (Python 3.15.2, 2026-12-03); re-prove after
any upgrade, because it reads pytest-bdd's internal scenario registry.

Fails the run (exit 1) on: no feature files; a feature or rule with no scenarios;
duplicate scenario names in one file; a scenario with no steps; an outline with no
example rows; an @skip, @skipif, @xfail or @wip tag; a scenario not bound to a
collected test. Runs before -m/-k deselection, so a filtered run is checked too.
A scenario skipped or xfailed at run time (pytest.skip/xfail in a step) is
reported as failed.
"""
from pathlib import Path

import pytest
from gherkin.parser import Parser
from pytest_bdd.scenario import scenario_wrapper_template_registry

FEATURES = Path(__file__).resolve().parents[2] / "artifacts" / "<product>" / "implement" / "features"
FORBIDDEN_TAGS = {"@skip", "@skipif", "@xfail", "@wip"}


def _is_scenario(item):
    return "_pytest_bdd_example" in getattr(item, "fixturenames", ())


def _bound_template(item):
    try:
        return scenario_wrapper_template_registry.get(getattr(item, "obj", None))
    except TypeError:  # not a function item
        return None


def _file_problems(path):
    feature = Parser().parse(path.read_text(encoding="utf-8")).get("feature") or {}
    problems, names, expected = [], set(), set()
    tags = [t["name"] for t in feature.get("tags", [])]
    children = list(feature.get("children", []))
    for child in list(children):
        if "rule" in child:
            tags += [t["name"] for t in child["rule"].get("tags", [])]
            if not any("scenario" in c for c in child["rule"]["children"]):
                problems.append(f"{path}: rule '{child['rule']['name']}' has no scenarios")
            children += child["rule"]["children"]
    scenarios = [c["scenario"] for c in children if "scenario" in c]
    if not scenarios:
        problems.append(f"{path}: no scenarios")
    for s in scenarios:
        where = f"{path}:{s['location']['line']} '{s['name']}'"
        tags += [t["name"] for t in s.get("tags", [])]
        for ex in s.get("examples", []):
            tags += [t["name"] for t in ex.get("tags", [])]
        if s["name"] in names:
            problems.append(f"{where}: duplicate scenario name (pytest-bdd keeps only one)")
        names.add(s["name"])
        expected.add((str(path), s["name"]))
        if not s["steps"]:
            problems.append(f"{where}: no steps")
        is_outline = s["keyword"].strip() in ("Scenario Outline", "Scenario Template") or s["examples"]
        if is_outline and not any(ex.get("tableHeader") and ex.get("tableBody") for ex in s["examples"]):
            problems.append(f"{where}: outline with no example rows")
    problems += [f"{path}: forbidden tag {t}" for t in sorted(set(tags) & FORBIDDEN_TAGS)]
    return problems, expected


@pytest.hookimpl(tryfirst=True)  # before -m/-k deselection, so a filtered run is still checked
def pytest_collection_modifyitems(session, config, items):
    problems, expected = [], set()
    files = sorted(FEATURES.rglob("*.feature"))
    if not files:
        problems.append(f"no feature files under {FEATURES}")
    for path in files:
        found, names = _file_problems(path.resolve())
        problems += found
        expected |= names
    bound = set()
    for item in items:
        template = _bound_template(item)
        if template is not None:
            bound.add((str(Path(template.feature.filename).resolve()), template.name))
    problems += [f"{f} '{n}': not bound to any collected test" for f, n in sorted(expected - bound)]
    if problems:
        pytest.exit("BDD guard failed:\n" + "\n".join(problems), returncode=1)


@pytest.hookimpl(wrapper=True)
def pytest_runtest_makereport(item, call):
    report = yield
    if _is_scenario(item) and report.skipped:  # skipped and xfailed both report as skipped
        reason = getattr(report, "wasxfail", None) or report.longrepr
        if hasattr(report, "wasxfail"):
            del report.wasxfail  # pytest does not count a failure that still carries it
        report.outcome = "failed"
        report.longrepr = f"scenario did not run: {reason}"
    return report
