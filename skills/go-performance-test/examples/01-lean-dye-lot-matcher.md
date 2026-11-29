# Lean: Dye-Lot Matcher (the lab that was run)

Self-contained. Read for the whole flow on a small product, and for what each verdict looks like on real output. Every file below was extracted from this page and the skill's templates into a fresh repository and run with Go 1.27.4 and benchstat v0.0.0-20261117185222-4febdb082b2c on an Apple M5 Mac (macOS, arm64), 2026-11-29. Outputs are copied from those runs, trimmed only where marked. GitHub Actions, a self-hosted runner and Linux were **not** run.

## Input

A lean product: one Go module for a wool shop's till that matches a customer's yarn sample to the closest dye lot. Lean changes the number of benchmarks, never the gate (D048.2). Requirement **NFR-PERF-01**: "matching a sample against the full 2,000-lot catalogue takes at most 50 µs on the till." No requirement says how much slowdown is acceptable, so the default 10% applies, labelled unverified.

### `go.mod`

```text
module example.com/dyelot

go 1.27
```

### `internal/dyelot/dyelot.go`

```go
// Package dyelot matches a customer's yarn sample to the closest dye lot.
package dyelot

import (
	"errors"
	"strconv"
	"strings"
)

// Colour is a CIELAB colour.
type Colour struct{ L, A, B float64 }

// Lot is one dye lot in the shop's catalogue.
type Lot struct {
	ID     string
	Colour Colour
}

// Nearest returns the lot whose colour is closest to sample (CIE76 distance,
// compared squared) and that squared distance; ties keep the first lot.
func Nearest(sample Colour, lots []Lot) (Lot, float64) {
	best, bestD := Lot{}, -1.0
	for _, l := range lots {
		dl, da, db := l.Colour.L-sample.L, l.Colour.A-sample.A, l.Colour.B-sample.B
		d := dl*dl + da*da + db*db
		if bestD < 0 || d < bestD {
			best, bestD = l, d
		}
	}
	return best, bestD
}

// Part is one dye in a recipe, in grams per kilogram of wool.
type Part struct {
	Dye   string
	Grams float64
}

// ParseRecipe reads "madder:12.5;weld:3".
func ParseRecipe(s string) ([]Part, error) {
	fields := strings.Split(s, ";")
	parts := make([]Part, 0, len(fields))
	for _, f := range fields {
		name, grams, ok := strings.Cut(f, ":")
		if !ok || name == "" {
			return nil, errors.New("dyelot: recipe part needs dye:grams")
		}
		g, err := strconv.ParseFloat(grams, 64)
		if err != nil {
			return nil, err
		}
		parts = append(parts, Part{Dye: name, Grams: g})
	}
	return parts, nil
}

// Label is the shelf label for a lot.
func Label(l Lot, grams int) string {
	var b strings.Builder
	b.Grow(32)
	b.WriteString(l.ID)
	b.WriteString(" ")
	b.WriteString(strconv.Itoa(grams))
	b.WriteString("g")
	return b.String()
}
```

### `internal/dyelot/dyelot_test.go`

```go
package dyelot

import "testing"

func TestNearest(t *testing.T) {
	lots := []Lot{{"A1", Colour{50, 10, 10}}, {"B2", Colour{20, -5, 0}}}
	got, _ := Nearest(Colour{48, 9, 11}, lots)
	if got.ID != "A1" {
		t.Fatalf("Nearest = %s, want A1", got.ID)
	}
}

func TestParseRecipe(t *testing.T) {
	parts, err := ParseRecipe("madder:12.5;weld:3")
	if err != nil || len(parts) != 2 || parts[0].Grams != 12.5 {
		t.Fatalf("ParseRecipe = %v, %v", parts, err)
	}
	if _, err := ParseRecipe("madder"); err == nil {
		t.Fatal("want an error for a part without grams")
	}
}

func TestLabel(t *testing.T) {
	if got := Label(Lot{ID: "A1"}, 250); got != "A1 250g" {
		t.Fatalf("Label = %q", got)
	}
}
```

The benchmark file is `../templates/benchmark-file.md`'s first block (`internal/dyelot/dyelot_perf_test.go`), the settings `../templates/settings.md`'s, the Makefile lines and `.gitignore` `../templates/make-targets.md`'s, the workflows `../templates/workflows.md`'s, unchanged; `scripts/` holds copies of the skill's two scripts.

## Setup check

`validate-go-performance-setup.sh .` on that repository: `0 FAIL, 2 WARN`, both "the percentage is the skill's default, unverified" (sec/op and allocs/op). `make perf-tools` installed benchstat into `.tools/` with macOS's own `/usr/bin/make` (GNU Make 3.81).

## What `b.Loop` does (a separate probe, Go 1.27.4)

| Benchmark style | Function runs per `-count` | ns/op for `square(i)` |
|---|---|---|
| `for i := 0; i < b.N; i++` with setup and `b.ResetTimer()` | 7 (setup repeated each time) | 0.22: the call was removed by the compiler |
| `for b.Loop()` | 1 | 1.54: the call was kept |
| `for b.Loop()` followed by a `b.N` loop | 1 | 1.53, no warning: the `b.N` loop ran untimed |

A metric reported with `b.ReportMetric` before `b.ResetTimer()` was missing from the output; reported after the loop, it appeared (`42.00 widgets/op`).

## Each verdict, as run

Pull-request mode unless stated; old code is the commit before the change; 10 alternating rounds each (77 seconds a run). Settings: 10% on sec/op, 0% on allocs/op, both default-unverified; 3 benchmarks x 2 metrics = 6 comparisons at 0.05 / 6 = 0.0083.

| Change | What the verdict printed (trimmed) | Verdict, exit |
|---|---|---|
| Doc comment only | `Nearest sec/op 2.106 µs 2.099 µs ~ (p=0.618 n=10)`; all rows `~`; limit met | PASS, 0 |
| `Nearest` computes `math.Sqrt(math.Pow(...))` | `Nearest sec/op 2.11 µs 37.76 µs +1689.43% (p=0.000 n=10) REGRESSION`; the 50 µs limit was still met | FAIL (report only), **0** |
| The same, release mode on the named runner | `+1741.73%` against `v0.1.0`; "the release is blocked" | FAIL, **1** |
| The same, with an `accept ... 2000 e5979b6` line | `ACCEPTED by the product owner 2026-11-29 (up to 2000%)` | PASS, 0 |
| The same, release mode on this Mac without the runner variables | "a release verdict runs on the dedicated self-hosted runner perf-runner-01; this run was on local runner local" | INVALID, 2 |
| `ParseRecipe` trims spaces | `ParseRecipe sec/op 93.97 ns 102.2 ns +8.76% (p=0.000 n=10) real, within 10%`; and `Nearest +0.8% p=0.030` became `~` at the corrected level | PASS, 0 |
| `Label` joins a slice | `Label sec/op +61.39%` and `Label allocs/op 2 -> 3 +50.00% (p=0.000 n=10)`, both REGRESSION | FAIL (report only), 0 |
| `BenchmarkLabel` renamed `BenchmarkShelfLabel` | "benchmark sets differ and are not declared ... ShelfLabel (new code only), Label (old code only)" | INVALID, 2 |
| The same, with `added` and `removed` lines | both listed as "not compared"; 4 comparisons at 0.0125 | PASS, 0 |
| One `Label` result deleted from a real `new.txt` | "results per benchmark must equal the fixed 10 rounds: Label (9)" | INVALID, 2 |
| Release with no earlier tag | "first release: no earlier release to compare; absolute limits only"; `Nearest 2.118 µs <= 50 µs met` | PASS, 0 |

Two things benchstat did that the verdict script handles: on a clean run it printed `all samples are equal` (every allocation row) and `summaries must be >0 to compute geomean` to stderr, which are not problems; with a renamed benchmark it printed `benchmark set differs from baseline; geomeans may not be comparable`, so declared one-sided benchmarks are left out of its input. It exited 0 every time.

## The noise on this Mac

Six runs of unchanged code against itself (a doc-only commit against `v0.1.0`):

| Run | Label | Nearest | ParseRecipe |
|---|---|---|---|
| 1 | -0.05% | -0.31% | -0.92% |
| 2 | -0.79% | -0.12% | -0.56% |
| 3 | +1.12% | +0.12% | +0.14% |
| 4 | -0.05% | -0.38% | -1.11% |
| 5 | +1.49% | +0.66% | +0.76% |
| 6 | -1.47% | +0.17% | +1.14% |

Change of the median, new against old. Largest 1.49%, mean of the sizes 0.63%; none of the 18 was significant, even at an uncorrected 0.05. Within a run, single results spread by up to 12% (`ParseRecipe`, run 3). Hence the proposed default of 10%: about six times the largest median shift, below the real 61% and 1689% slowdowns, above the real 8.76% one. It holds for this Mac only; a hosted runner (2 or 4 vCPU on shared hardware) and the product's own release runner are unmeasured, so the default stays labelled unverified until the product measures its runner the same way.

## Output

`artifacts/dyelot/quality/test-reports/go-performance-report.md` from `../templates/performance-report.md`, filled from `perf-out/verdict.txt` of the release run, with the six trend lines appended to `perf/trend.csv`, put to the product owner for approval.
