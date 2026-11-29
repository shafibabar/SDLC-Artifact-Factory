# Template: a Benchmark File

Self-contained. Copy when adding a benchmark the comparison will judge. The file below is the lab's own (`../examples/01-lean-tea-blend-counter.md`) and was run with Python 3.14.4, pytest 9.2.0 and pytest-benchmark 5.3.1; replace the package, the functions, the requirement ids and the iteration counts with the product's. Rules behind each line: `../references/what-to-benchmark.md`.

### `tests/performance/test_blends_performance.py`

```python
"""Speed of the counter's hot paths, compared old against new by run-python-performance.sh.

Every test here is marked performance and uses benchmark.pedantic, so each run
times the same fixed number of rounds and calls (the comparison needs that).
"""

import asyncio
import tracemalloc

import pytest

from teablend.blends import Blend, build_flavour_index, label, nearest_blends, parse_recipe, quote

pytestmark = pytest.mark.performance


def catalogue(n: int) -> list[Blend]:
    """n blends spread over the flavour space, the same every run."""
    return [Blend(f"B{i:04d}", i % 10 + 0.5, (i * 7) % 10, (i * 3) % 10, (i * 11) % 10) for i in range(n)]


def peak_bytes(fn, *args) -> int:
    """Peak memory traced while fn(*args) runs once, outside the timed rounds."""
    tracemalloc.start()
    try:
        tracemalloc.reset_peak()
        fn(*args)
        return tracemalloc.get_traced_memory()[1]
    finally:
        tracemalloc.stop()


# NFR-PERF-01: suggesting the five closest blends from the 3,000-blend
# catalogue takes at most 5 ms. The limit lives in perf/settings.conf.
def test_nearest_blends(benchmark) -> None:
    cat = catalogue(3000)  # setup: outside the timed call
    result = benchmark.pedantic(nearest_blends, args=((4.0, 2.0, 7.0, 1.0), cat), rounds=20, iterations=15, warmup_rounds=2)
    assert len(result) == 5


# NFR-MEM-01: building the flavour index for the 3,000-blend catalogue peaks
# at no more than 64 KiB. Speed is delta only; peak memory has a limit.
def test_build_flavour_index(benchmark) -> None:
    cat = catalogue(3000)
    benchmark.extra_info["peak_bytes"] = peak_bytes(build_flavour_index, cat)
    result = benchmark.pedantic(build_flavour_index, args=(cat,), rounds=20, iterations=50, warmup_rounds=2)
    assert sum(len(v) for v in result.values()) == 3000


# Delta only: no requirement states a number for these three.
def test_parse_recipe(benchmark) -> None:
    result = benchmark.pedantic(parse_recipe, args=("assam:40;ceylon:35;bergamot:2;cornflower:0.5",), rounds=20, iterations=15000, warmup_rounds=2)
    assert result[2] == ("bergamot", 2.0)


def test_label(benchmark) -> None:
    blend = Blend("EG01", 0, 0, 0, 0)
    result = benchmark.pedantic(label, args=(blend, 250), rounds=20, iterations=80000, warmup_rounds=2)
    assert result == "EG01 250g"


def test_quote(benchmark) -> None:
    # Coroutine code: one event loop for the whole test, started outside the
    # timing; each timed call runs the coroutine to completion on it.
    grams = [250, 100, 50] * 20
    with asyncio.Runner() as runner:
        result = benchmark.pedantic(lambda: runner.run(quote(grams, 6.0)), rounds=20, iterations=200, warmup_rounds=2)
    assert result == 480.0
```

Also give `tests/performance/` an empty `__init__.py`, as every folder under `tests/` has one (`python-unit-test`).

## Choosing `rounds` and `iterations`

`iterations` calls make one timed round; choose it so one round takes a few milliseconds (here about 5 ms), so the clock's resolution and one interruption matter little. Keep `rounds=20` and `warmup_rounds=2` unless a benchmark is very slow. Once a benchmark is in use, its numbers change only in a commit of their own, compared against itself, because the verdict refuses a run whose rounds or iterations differ between the old and the new code.

## When the cost depends on the input: named cases

The verdict compares each benchmark by its name, so a slowdown in one case is not averaged away by another. pytest names each case after its parameter:

```python
@pytest.mark.parametrize("size", [300, 3000])
def test_nearest_blends_by_size(benchmark, size: int) -> None:
    cat = catalogue(size)
    result = benchmark.pedantic(nearest_blends, args=((4.0, 2.0, 7.0, 1.0), cat), rounds=20, iterations=15, warmup_rounds=2)
    assert len(result) == 5
```

The settings name these `test_nearest_blends_by_size[300]` and `test_nearest_blends_by_size[3000]`.

## Checklist for each benchmark

- [ ] In `tests/performance/`, in a file with `pytestmark = pytest.mark.performance`
- [ ] A comment naming the NFR or SLO id it serves, or the profile that showed it hot
- [ ] `benchmark.pedantic(..., rounds=, iterations=, warmup_rounds=)`; never `benchmark(...)`
- [ ] Setup before the call; the result asserted after it
- [ ] A coroutine run through one `asyncio.Runner` in a plain (not `async def`) test
- [ ] `extra_info["peak_bytes"]` only where a requirement states a memory limit
- [ ] Fixed inputs: no random seed, clock, network, database or file outside the repository
