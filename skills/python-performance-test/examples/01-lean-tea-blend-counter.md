# Lean: Tea-Blend Counter (the lab that was run)

Self-contained. Read for the whole flow on a small product, and for what each verdict looks like on real output. Every file below was extracted from this page and the skill's templates into a fresh repository and run with Python 3.14.4 (uv-managed), uv 0.13.9, pytest 9.2.0, pytest-asyncio 1.5.0, pytest-benchmark 5.3.1 and scipy 1.18.1 on an Apple-silicon Mac (macOS, arm64), 2026-11-29. Outputs are copied from those runs, trimmed only where marked. GitHub Actions, a self-hosted runner and Linux were **not** run.

## Input

A lean product: one Python package for a tea shop's counter that suggests blends close to a customer's taste. Lean changes the number of benchmarks, never the gate (D048.2). Requirements:

- **NFR-PERF-01:** "Suggesting the five closest blends from the 3,000-blend catalogue takes at most 5 ms on the counter."
- **NFR-MEM-01:** "Building the flavour index for the 3,000-blend catalogue peaks at no more than 64 KiB."

No requirement says how much slowdown is acceptable, so the default 10% applies, labelled unverified. Memory is gated for the index build only.

### `pyproject.toml`

```toml
[project]
name = "teablend"
version = "0.1.0"
requires-python = ">=3.14"

[build-system]
requires = ["hatchling"]
build-backend = "hatchling.build"

[tool.hatch.build.targets.wheel]
packages = ["src/teablend"]

[dependency-groups]
dev = [
    "pytest==9.2.0",
    "pytest-asyncio==1.5.0",
    "pytest-benchmark==5.3.1",
    "scipy==1.18.1",
]

[tool.pytest.ini_options]
asyncio_mode = "auto"
asyncio_default_fixture_loop_scope = "function"
asyncio_default_test_loop_scope = "function"
testpaths = ["tests"]
pythonpath = [".", "src"]
strict = true
empty_parameter_set_mark = "fail_at_collect"
filterwarnings = [
    "error::RuntimeWarning",
    "error::pytest.PytestUnraisableExceptionWarning",
    "error::pytest.PytestCollectionWarning",
    "error::pytest.PytestAssertRewriteWarning",
]
markers = [
    "performance: old-against-new speed comparison; run only by run-python-performance.sh",
]
```

### `.python-version`

```text
3.14.4
```

### `.gitignore`

```text
.venv/
perf-out/
.pytest_cache/
.benchmarks/
__pycache__/
```

### `src/teablend/__init__.py`

```python
"""Tea-blend matching for a tea shop's counter."""
```

### `src/teablend/blends.py`

```python
"""Match a customer's taste profile to the closest blends in the catalogue."""

from __future__ import annotations

import heapq
from dataclasses import dataclass


@dataclass(frozen=True)
class Blend:
    code: str
    malt: float
    floral: float
    smoke: float
    citrus: float


Profile = tuple[float, float, float, float]


def nearest_blends(profile: Profile, catalogue: list[Blend], k: int = 5) -> list[str]:
    """Codes of the k blends closest to the profile (squared distance), closest first."""
    m, f, s, c = profile

    def distance(b: Blend) -> float:
        return (b.malt - m) ** 2 + (b.floral - f) ** 2 + (b.smoke - s) ** 2 + (b.citrus - c) ** 2

    return [b.code for b in heapq.nsmallest(k, catalogue, key=distance)]


def build_flavour_index(catalogue: list[Blend]) -> dict[int, list[str]]:
    """Blend codes grouped by their dominant malt band (0 to 9)."""
    index: dict[int, list[str]] = {}
    for b in catalogue:
        index.setdefault(min(int(b.malt), 9), []).append(b.code)
    return index


def parse_recipe(text: str) -> list[tuple[str, float]]:
    """Read "assam:40;ceylon:35" into (tea, grams) pairs."""
    parts = []
    for field in text.split(";"):
        name, sep, grams = field.partition(":")
        if not sep or not name:
            raise ValueError("recipe part needs tea:grams")
        parts.append((name, float(grams)))
    return parts


def label(blend: Blend, grams: int) -> str:
    """The shelf label for a blend."""
    return f"{blend.code} {grams}g"


async def quote(grams: list[int], price_per_100g: float) -> float:
    """Price an order of several bags, rounded to pennies."""
    total = 0.0
    for g in grams:
        total += g * price_per_100g / 100
    return round(total, 2)
```

### `tests/unit/test_blends.py`

```python
import pytest

from teablend.blends import Blend, build_flavour_index, label, nearest_blends, parse_recipe, quote


def test_nearest_blends_closest_first() -> None:
    cat = [Blend("A", 1, 1, 1, 1), Blend("B", 5, 5, 5, 5), Blend("C", 2, 1, 1, 1)]
    assert nearest_blends((1, 1, 1, 1), cat, k=2) == ["A", "C"]


def test_build_flavour_index_bands() -> None:
    assert build_flavour_index([Blend("A", 3.5, 0, 0, 0), Blend("B", 12, 0, 0, 0)]) == {3: ["A"], 9: ["B"]}


def test_parse_recipe() -> None:
    assert parse_recipe("assam:40;bergamot:2.5") == [("assam", 40.0), ("bergamot", 2.5)]
    with pytest.raises(ValueError):
        parse_recipe("assam")


def test_label() -> None:
    assert label(Blend("EG01", 0, 0, 0, 0), 250) == "EG01 250g"


async def test_quote() -> None:
    assert await quote([250, 100], 6.0) == 21.0
```

Each folder under `tests/` has an empty `__init__.py`. The benchmark file is `../templates/benchmark-file.md`'s first block, the settings `../templates/settings.md`'s, the Makefile lines `../templates/make-targets.md`'s, the workflows `../templates/workflows.md`'s, unchanged; `scripts/` holds copies of the skill's two scripts; `uv.lock` came from `uv lock`.

## Setup check

`validate-python-performance-setup.sh .` on that repository: `0 FAIL, 3 WARN`: the percentage is the skill's default, unverified, and NFR-PERF-01 and NFR-MEM-01 are not found under `artifacts/` (the lab has no requirement documents).

## Old code really is old

Every round writes pytest-benchmark's `commit_info.id`; all ten old files carried the release tag's commit and all ten new files the new one, and the verdict checks this on every run. Each tree had its own `.venv` from its own `uv.lock`, and the slowdown below appeared on the new side only.

## Each verdict, as run

Pull-request mode unless stated; old code is `v0.1.0`; 10 alternating rounds each (16 seconds a run). Settings as the template: 10% default-unverified; 5 benchmarks, so each is tested at 0.05 / 5 = 0.01.

| Change | What the verdict printed (trimmed) | Verdict, exit |
|---|---|---|
| Doc comment only | every row `~`, for example `test_quote 30.78 µs 31.42 µs ~ (+2.09%) p=0.28`; both limits met | PASS, 0 |
| `nearest_blends` computes `math.sqrt(math.pow(...))` | `test_nearest_blends 392.9 µs 505.2 µs +28.58% p=1.08e-05 REGRESSION`; the 5 ms limit was still met | FAIL (report only), **0** |
| The same, release mode with the runner variables set to `self-hosted` and `perf-runner-01` | `+29.37%` against `v0.1.0`; "the release is blocked" | FAIL, **1** |
| The same, with an `accept test_nearest_blends 40 4fb27e1 2026-11-29 \| ...` line | `ACCEPTED by the product owner 2026-11-29 (up to 40%)` | PASS, 0 |
| The same, release mode on this Mac without the runner variables | "a release verdict runs on the dedicated self-hosted runner perf-runner-01; this run was on local runner local" | INVALID, 2 |
| `parse_recipe` strips spaces and tabs first | `test_parse_recipe 369.6 ns 384.9 ns +4.13% p=1.08e-05 real, within 10%` | PASS, 0 |
| `parse_recipe` strips spaces only | `+1.74% p=0.0355`: `~` at the corrected 0.01 | PASS, 0 |
| `build_flavour_index` keeps a sorted copy | `+272.48% REGRESSION` and `peak memory <= 65536 B NFR-MEM-01 largest peak 259848 B EXCEEDED` | FAIL (report only), 0 |
| `test_label` renamed `test_shelf_label` | "benchmark sets differ and are not declared ... test_shelf_label (new code only), test_label (old code only)" | INVALID, 2 |
| The same, with `added` and `removed` lines | both listed as "not compared"; 4 benchmarks at 0.0125 | PASS, 0 |
| `test_label` written as plain `benchmark(label, blend, 250)` | "rounds and iterations differ between runs ((20, 80000) and (162154, 100))" | INVALID, 2 |
| One round's `new-007.json` deleted | "must hold exactly 10 JSON files a side; missing ['new-007.json']" | INVALID, 2 |
| `--python /usr/bin/python3` (no scipy) | "scipy's Mann-Whitney U test could not run" | INVALID, 2 |
| Release with no earlier tag | "first release: no earlier release to compare; absolute limits only"; `506.6 µs <= 5 ms met` | PASS, 0 |

The plain `benchmark(...)` run also showed why `pedantic` is required: pytest-benchmark chose 162,154 rounds in one run and 157,903 in the next.

## The figure per round and the noise on this Mac

Twelve runs of unchanged code against itself (a doc-only commit against `v0.1.0`), change of the centre with the median per round (the figure the lab first chose; the verdict now uses the mean, see below):

| Run | build_flavour_index | label | nearest_blends | parse_recipe | quote |
|---|---|---|---|---|---|
| 1 | -0.94% | -0.15% | -0.12% | +0.70% | -1.79% |
| 2 | +0.04% | +0.06% | +0.10% | +0.27% | +2.26% |
| 3 | -0.39% | -0.19% | -0.31% | -0.23% | -0.69% |
| 4 | +0.17% | -0.69% | +0.73% | +0.20% | -2.75% |
| 5 | +0.17% | +0.07% | -0.34% | +0.45% | -2.09% |
| 6 | +0.04% | -0.29% | -0.21% | +0.14% | +0.37% |
| 7 | -0.23% | -0.39% | +0.03% | -0.15% | -1.92% |
| 8 | -0.54% | -0.48% | +0.39% | -0.34% | +0.62% |
| 9 | -0.13% | -0.23% | +0.60% | +0.12% | -0.83% |
| 10 | +0.69% | -0.36% | +0.04% | +0.77% | -1.79% |
| 11 | +0.05% | -0.43% | -0.24% | +0.02% | -3.06% |
| 12 | +0.03% | +0.03% | -0.34% | -0.13% | +0.43% |

Largest 3.06% (the coroutine benchmark), mean of the sizes 0.54%; none of the 60 significant at the corrected 0.01 (two at an uncorrected 0.05). The same runs with the mean per round: largest 1.93%, mean 0.48%, the same two at 0.05. The median's rounds were steadier (round-to-round variation 1.15% against 2.04%, median over 120 samples), but the product owner chose the mean per round on 2026-11-29 for consistency with `go-performance-test` (`../references/comparison-and-verdict.md`). The verdict outputs in the table above were produced with the median per round; they were not re-run with the mean. Within a run, single per-round figures spread by up to 34%. Hence the default of 10%: about three times the largest shift (five times the mean figure's 1.93%), below the real 28.6% slowdown, above the real 4.13% one. It holds for this Mac only; a hosted runner and the product's own release runner are unmeasured, so the default stays labelled unverified until the product measures its runner the same way.

## scipy against benchstat

The figures of all these runs, plus synthetic samples with and without ties, were given to benchstat (pinned, built with Go 1.27.4 in a scratch folder) and to scipy. 89 of 94 p-values printed the same to three decimals, including all 75 from real runs; the five that differed were tied samples at 20 and 25 a side, by at most 0.003.

## Output

`artifacts/teablend/quality/test-reports/python-performance-report.md` from `../templates/performance-report.md`, filled from `perf-out/verdict.txt` of the release run, with the trend lines appended to `perf/trend.csv`, put to the product owner for approval.
