# Template: pyproject.toml Additions and .gitignore

Self-contained. Merge into the product's one `pyproject.toml` (`python-makefile` owns the file, `python-unit-test` the rest of the pytest settings). Run on Python 3.14.4 with uv 0.13.9, 2026-11-29; other versions are unverified.

## The dev group: three exact pins

```toml
[dependency-groups]
dev = [
    "pytest==9.2.0",
    "pytest-asyncio==1.5.0",
    "pytest-benchmark==5.3.1",
    "scipy==1.18.1",
]
```

Keep the product's other dev pins (`python-unit-test` lists them); these four are the ones this skill needs. scipy computes the significance test (product owner, 2026-11-29); 1.18.1 was the latest on PyPI on 2026-11-29 (wheels for CPython 3.12 to 3.15) and is the version the lab ran; a newer one is a deliberate upgrade that reruns the lab. Run `uv lock` after changing any pin: each side's environment is built from its own `uv.lock` with `uv sync --frozen`, so a pin that is not locked is not installed.

## The marker

Add to `[tool.pytest.ini_options]`, beside the markers already there:

```toml
markers = [
    "performance: old-against-new speed comparison; run only by run-python-performance.sh",
]
```

`strict = true` (`python-unit-test`) makes a misspelt mark an error instead of a test that silently selects nothing.

## Keeping benchmarks out of the other runs

- The coverage gate already leaves `tests/performance/` out with `--skip-suite performance` (`python-unit-test`, `python-makefile`), so benchmarks never run inside `make test`.
- A plain `pytest` in a developer's shell does collect them and times each one once through the fixture; that is harmless, and never a verdict.
- No `-n` (pytest-xdist) on any performance command: pytest-benchmark switches itself off under xdist. The runner also passes `-p no:xdist` and clears `addopts`.

### `.gitignore` (add)

```text
perf-out/
.venv/
.benchmarks/
```

The runner refuses to start on a tree with uncommitted or untracked files, because the new code it records is the commit.
