# Template: a Benchmark File

Self-contained. Copy when adding a benchmark the comparison will judge. The file below is the lab's own (`examples/01-lean-dye-lot-matcher.md`) and was compiled and run with Go 1.27.4; replace the package, the functions and the requirement id with the product's. Rules behind each line: `../references/what-to-benchmark.md`.

### `internal/<package>/<name>_perf_test.go`

```go
//go:build perf

package dyelot

import (
	"fmt"
	"testing"
)

// catalogue builds n lots spread over the colour space, the same every run.
func catalogue(n int) []Lot {
	lots := make([]Lot, n)
	for i := range lots {
		f := float64(i)
		lots[i] = Lot{ID: fmt.Sprintf("L%04d", i), Colour: Colour{L: float64(i % 100), A: f/10 - 100, B: 100 - f/20}}
	}
	return lots
}

// NFR-PERF-01: matching a sample against the full 2,000-lot catalogue takes
// at most 50 µs on the till. The limit lives in perf/settings.conf.
func BenchmarkNearest(b *testing.B) {
	lots := catalogue(2000) // setup: before the loop, not timed
	sample := Colour{L: 52, A: 18, B: -7}
	for b.Loop() {
		Nearest(sample, lots)
	}
}

// Delta only: no requirement states a number for these two.
func BenchmarkParseRecipe(b *testing.B) {
	for b.Loop() {
		ParseRecipe("madder:12.5;weld:3;indigo:0.75;cochineal:4")
	}
}

func BenchmarkLabel(b *testing.B) {
	lot := Lot{ID: "L0042"}
	for b.Loop() {
		Label(lot, 250)
	}
}
```

## When the cost depends on the input: named cases

benchstat compares each sub-benchmark by name, so a slowdown in one case is not averaged away by the others. Fixtures are built inside `b.Run`, before the loop:

```go
func BenchmarkNearestBySize(b *testing.B) {
	for _, n := range []int{200, 2000} {
		b.Run(fmt.Sprintf("lots=%d", n), func(b *testing.B) {
			lots := catalogue(n)
			sample := Colour{L: 52, A: 18, B: -7}
			for b.Loop() {
				Nearest(sample, lots)
			}
		})
	}
}
```

The settings name these `NearestBySize/lots=200` and `NearestBySize/lots=2000` (benchstat's name without `Benchmark` and without the `-<GOMAXPROCS>` suffix).

## Checklist for each benchmark

- [ ] First line `//go:build perf`
- [ ] A comment naming the NFR or SLO id it serves, or the profile that showed it hot
- [ ] Setup before `for b.Loop()`; the measured call written inside the braces
- [ ] No `b.N` loop anywhere in the function; `b.ReportMetric`, if any, after the loop
- [ ] Fixed inputs: no random seed, clock, network or database
