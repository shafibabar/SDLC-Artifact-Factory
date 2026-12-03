# Go Benchmark Comparison in CI: Official Documentation and Source
**Authors:** The Go project (pkg.go.dev, go.dev, go.googlesource.com/perf and its github.com/golang/perf mirror, go.googlesource.com/proposal); GitHub (docs.github.com, actions/checkout, actions/setup-go); the Git project (git-scm.com); NIST/SEMATECH (e-Handbook of Statistical Methods)
**Domain:** Testing (performance, Go); issue #1499 follow-up to `benchstat-official-docs.md`

Accessed 2026-11-29. Nothing was run or installed; every page was read through a summarising fetch tool. This note does not repeat `benchstat-official-docs.md` (output shape, Mann-Whitney U, alpha 0.05, at least 10 runs, `~`), `go-toolchain-official-docs.md` (`b.Loop` exists, `-run` splitting, test cache) or `github-actions-official-docs.md` (required checks, triggers); it extends them.

Versions and sources:
- benchstat / `golang.org/x/perf`: latest **v0.0.0-20261117185222-4febdb082b2c**, commit `4febdb082b2ce2a0f9f6f496698aa5a2273279b8`, time 2026-11-17T18:52:22Z (https://proxy.golang.org/golang.org/x/perf/@latest). Docs: [BS] https://pkg.go.dev/golang.org/x/perf/cmd/benchstat; [BM] https://pkg.go.dev/golang.org/x/perf/benchmath (both show that version). Source, `master` of the GitHub mirror: [M] https://raw.githubusercontent.com/golang/perf/master/cmd/benchstat/main.go; [T] .../cmd/benchstat/internal/benchtab/table.go; [SA] .../benchmath/sample.go; [R] .../README.md.
- Go: current stable **go1.27.4**, previous line go1.26.11 (https://go.dev/dl/?mode=json). [TP] https://pkg.go.dev/testing (go1.27.4); [GO] https://pkg.go.dev/cmd/go (go1.27.4); [TJ] https://pkg.go.dev/cmd/test2json (go1.27.4); [N124] https://go.dev/doc/go1.24; [MOD] https://go.dev/ref/mod; [FMT] https://go.googlesource.com/proposal/+/master/design/14313-benchmark-format.md (Cox, Clements, last updated February 2016).
- Git 2.56 (page "last updated in 2.56.0"): [WT] https://git-scm.com/docs/git-worktree.
- Statistics: [NIST] NIST/SEMATECH e-Handbook, section 7.4.7.3 "Bonferroni's method", https://www.itl.nist.gov/div898/handbook/prc/section4/prc473.htm; [HOLM] Holm, S. (1979), "A simple sequentially rejective multiple test procedure", *Scandinavian Journal of Statistics* 6(2): 65-70, https://www.jstor.org/stable/4615733 (bibliographic record and abstract only; full text not read).
- GitHub: [GH] https://docs.github.com/en/actions/reference/runners/github-hosted-runners; [SH] https://docs.github.com/en/actions/concepts/runners/self-hosted-runners; [SEC] https://docs.github.com/en/actions/reference/security/secure-use; releases via https://api.github.com/repos/actions/checkout/releases/latest and https://api.github.com/repos/actions/setup-go/releases/latest, tag refs via `.../git/ref/tags/<tag>`.

## Core Concepts

### 1. benchstat machine-readable output
- **`-format`** takes `text` (default) or `csv`; anything else errors with "-format must be text or csv". Help text: "csv - comma-separated values (warnings will be written to stderr)" [M]. Neither [BS] nor the package doc mentions `-format`; it is visible only in source and `-h`.
- Other flags in source not listed on [BS]: `-alpha` ("consider change significant if p < α", default from `benchmath.DefaultThresholds` = 0.05 [SA]) and `-confidence` (default 0.95) [M]. Defaults of `-table` `.config`, `-row` `.fullname`, `-col` `.file`, `-filter` `*` [M].
- **CSV layout, per table** (`ToCSV` in [T]):
  1. One or more configuration header rows (one per field of the column projection, by default the file/label), first cell empty, the label placed above each column group.
  2. One column-header row: first cell empty, then per input `<unit>,CI`; every input after the first adds `vs base,P`.
  3. One data row per benchmark: first cell the row key (benchmark name), then per input `center,CI%`; later inputs add `delta,comparison`.
  4. A summary row whose first cell is the table's summary label (the text output shows `geomean` [BS]; the label is set outside `ToCSV`), with each summary value and `%+.2f%%` ratio, or `?` when no ratio.
  - No blank row between tables is written by `ToCSV`; a missing cell in the middle becomes empty fields, trailing missing cells are omitted, so **rows can have different lengths**. `ToCSV` writes the summary row even for a one-row table, unlike text output [T].
  - Warnings go to stderr, prefixed with a spreadsheet-style cell reference (`<col><row>: msg`) [T].
- **Cell formats** ([SA], `benchmath`):
  - centre: `fmt.Sprint(float64)` [T], so raw Go float text in the table's unit (scientific notation is possible; inference from `fmt.Sprint`).
  - CI: `PctRangeString` gives `"%.0f%%"` (e.g. `1%`, no `±`), or `∞`, `?`, `0%`.
  - delta (`vs base`): `~` when `P > Alpha`; `0.00%` when centres are equal; `?` when the old centre is 0; otherwise `%+.2f%%` (e.g. `-17.20%`).
  - P column (`Comparison.String`): `p=%0.3f ` (omitted when P is exactly 0) followed by `n=N` if both samples are the same size, else `n=N1+N2`. So `p=0.000` in output means p < 0.0005, not 0.
- **Stability:** no doc or source comment says the CSV (or text) format is stable or versioned [T] [BS]. benchstat has no tagged releases, only pseudo-versions [proxy].
- **Install and pin:** [R] says `go install golang.org/x/perf/cmd/...@latest`. [MOD]: `go install pkg@version` builds in module-aware mode ignoring the local `go.mod`; a pseudo-version is `vX.0.0-yyyymmddhhmmss-<12-char commit prefix>`. Hence `go install golang.org/x/perf/cmd/benchstat@v0.0.0-20261117185222-4febdb082b2c` (the pinned form is this note's application of [MOD]).

### 2. Interleaving and the `go test` flags
- benchstat: interleave before and after runs rather than 10 of one then 10 of the other; idle machine, not on battery; example `go test -run='^$' -bench=. -count=10 > old.txt` [BS] [M]. For units with no noise, set `assume=exact` [M].
- `go test` flags [GO]: `-bench regexp` (no benchmarks by default); `-benchtime t`, with `Nx` meaning exactly N iterations; `-count n` runs each test, benchmark and fuzz seed n times (default 1); `-cpu` a list of GOMAXPROCS values; `-benchmem` prints allocation statistics (C allocations not counted). The `'^$'` value of `-run` is used in benchstat's own example; [GO] does not describe it (that it matches no test is regex semantics).
- `go test` with `-bench` prints full output even for passing packages; `-bench` is not among the cacheable flags (inference from the cacheable list) [GO].
- **Building the old revision:** `git worktree add -d <path> [<commit-ish>]` creates a "throwaway" worktree with detached HEAD, sharing the repository; `git worktree remove` removes only clean worktrees unless `--force` [WT]. Running `go test` inside each worktree and alternating them is **design, not documented** by Go or benchstat.

### 3. Multiple comparisons
- benchstat: "if you compare a large number of benchmarks, you should expect that about 5% of them will report a statistically significant change"; rerunning until a change appears is "multiple testing", a common statistical error; fix the run count in advance [BS].
- benchstat has **no correction flag**. Source TODO: "Add a flag to perform Holm–Bonferroni correction for family-wise error rates. This can be done after-the-fact on a collection of benchstat.Comparison values." [M]
- [NIST] 7.4.7.3: for g pre-chosen comparisons, build each interval at confidence `1 - α/g`, so overall confidence is at least `1 - α` (Bonferroni). The page does not mention Holm.
- [HOLM]: a sequentially rejective Bonferroni test controlling family-wise error for any combination of true hypotheses (from the abstract). Standard statement of the steps (sort the g p-values ascending; reject while `p(i) <= α/(g - i + 1)`; stop at the first failure) is [unverified] here because the full text was not read.
- No other official Go guidance on correction was found [unverified that none exists, e.g. on the Go wiki, which was not searched].

### 4. `testing.B.Loop` [TP] [N124]
- Added in go1.24.0 [TP]; Go 1.24 released February 2025 [N124]. `for b.Loop() { ... }`; "New benchmarks should prefer using B.Loop" [TP].
- Timer: the first call resets the timer, so setup before the loop is not measured; when it returns false it stops the timer, so cleanup is not measured. The benchmark function runs **once per measurement** (once per `-count` [N124]), unlike `b.N` style which reruns setup.
- After the loop, `b.N` holds the total iterations, usable for averages. **Use `Loop` or a `b.N` loop, never both.**
- Dead-code elimination: arguments to and results from calls, and assigned variables, inside the loop body are kept alive (currently a compiler transformation inserting `runtime.KeepAlive`). Applies only to statements syntactically inside the braces, and only if the condition is written exactly `b.Loop()`.
- `ResetTimer` zeroes elapsed time, allocation counters and **deletes user-reported metrics**; does not change whether the timer runs. With `Loop`, [TP] gives no rule for calling `ResetTimer`/`StopTimer`/`StartTimer`; inside `RunParallel` bodies they must not be used (global effect).
- `ReportAllocs` = `-benchmem` for that benchmark only. `ReportMetric` adds "n unit"; per-iteration metrics divide by `b.N`, units end in `/op` by convention; it overrides earlier values for the same unit; setting `ns/op` to 0 suppresses it. The `Loop` example in [TP] calls `ReportMetric` after the loop. Inference: call `ReportMetric` after any `ResetTimer`, since a reset deletes it.
- **`go` directive:** [N124] states no `go.mod` requirement for `B.Loop`; [MOD] says the directive gates language features and since Go 1.21 toolchains refuse modules declaring a newer version, and says nothing on standard-library APIs. So a go1.24+ toolchain is required to compile it; requiring `go 1.24` in `go.mod` is a design choice [unverified that the keep-alive transformation depends on the module's language version].

### 5. Benchmark noise on GitHub-hosted runners [GH] [SH]
- Each standard hosted runner is a new VM; `ubuntu-slim` single-CPU runners are containers on a shared VM. Linux runners "use a multi-cloud compute pool"; macOS runs in GitHub's own macOS cloud.
- Specs: public repos `ubuntu-latest` 4 vCPU, 16 GB, 14 GB SSD, x64; private repos 2 vCPU, 8 GB, 14 GB SSD; `macos-latest` 3 vCPU (M1), 7 GB, 14 GB, arm64 for both. Label targets (Ubuntu 24.04, macOS 26 arm64) are inferred from the linked image readmes.
- Larger runners (Team and Enterprise Cloud plans) are managed VMs with more resources. Self-hosted runners give "more control of hardware" and need not be clean per job; [SEC] says they "should almost never be used for public repositories".
- **No official source found quantifies benchmark variance on hosted runners**, and [GH] says nothing about performance consistency, noisy neighbours or benchmarking. Any noise figure is [unverified].

### 6. Action versions and pinning
- `actions/checkout` latest **v7.0.1**, published 2026-07-20, tag commit `3d3c42e5aac5ba805825da76410c181273ba90b1`.
- `actions/setup-go` latest **v7.1.0**, published 2026-11-17, tag commit `d8cbb8045d7f43706b9177cceb36c1f91a6644d5`; v6.3.0 notes "Update default Go module caching to use go.mod" (no further detail read).
- [SEC]: pin to a full-length commit SHA (an attacker would need a SHA-1 collision); check the SHA comes from the action's repository, not a fork; Dependabot updates SHA pins and keeps a same-line `# <tag>` comment current, but raises no alerts for SHA-pinned actions. A workflow dependency lockfile is called "the strongest protection available, and supersedes SHA pinning" for repositories that adopt it.

### 7. `go test -json` and the benchmark format
- [FMT] makes the existing `go test -bench` output the defined format: result lines `Benchmark<Name> <iterations> <value> <unit> [<value> <unit>...]` (even field count, at least four); configuration lines `key: value` with a lower-case key; other lines (blank, `#`) are ignored. benchstat reads this format [BS].
- [TJ]: under `-json` (`go test -json` converts output with test2json [GO]), a benchmark's result line is an event with `Action == "output"` and **no `Test` field**; extra log output carries `Test` set to the benchmark name and ends with `bench` or `fail`; benchmarks have no `pause` events. Concatenating all `Output` fields reproduces the exact original output.
- Inference: feed benchstat the plain text (or the concatenated `Output` fields), not the JSON stream. Whether benchstat can read JSON directly is [unverified] (not documented on [BS]).

## Actionable Techniques (design, not documented, unless cited)

1. Install benchstat by pseudo-version (§1) in CI; record it beside the gate script.
2. Build base in `git worktree add -d ../base <base-sha>` [WT]; loop k times, each time `go test -run='^$' -bench=<re> -count=1 -benchmem` in base then head, appending to `old.txt` / `new.txt` (interleaving per [BS]; the loop shape is design). Fix k (10 minimum, 20 better [BS]) before running.
3. Run `benchstat -format csv old.txt new.txt > out.csv 2> warn.txt`; a tested parser reads rows by header names (`vs base`, `P`), tolerates short rows and multiple header rows, treats `~` as no change, and fails closed on any unexpected cell or non-empty stderr. Pin the benchstat version because the format is unpromised (§1).
4. Correct for multiplicity yourself: parse `p=` and apply Holm (or Bonferroni `α/g` [NIST]) across the g benchmarks before applying any percentage threshold. Note `p=` absent means p was exactly 0.
5. Write benchmarks with `for b.Loop()`, setup before it, `b.ReportMetric` after it; never mix with `b.N` [TP]. Set toolchain ≥ go1.24 (current go1.27.4).
6. Pin `actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1 # v7.0.1` and `actions/setup-go@d8cbb8045d7f43706b9177cceb36c1f91a6644d5 # v7.1.0` [SEC].
7. Treat hosted-runner timings as noisy and unquantified; prefer comparing base and head in the same job on the same VM (design), and consider a larger or dedicated runner for a blocking gate (no source rates their stability).

## Applies To

| Skill/Agent | Gap | What the docs add |
|---|---|---|
| go-performance-test | #1499 rebuild; W3B-14 to 16 | CSV layout for a gate parser, pinning, interleaving, multiplicity, `b.Loop` rules, runner facts |
| go-makefile | B-4 | benchstat install and invocation |
| ci-pipeline | action pinning | Current SHAs and Dependabot behaviour |

## Candidate New Skills/Agents

None.

## Key Terminology

Pseudo-Version, Interleaving, Family-Wise Error Rate, Bonferroni Correction, Holm-Bonferroni, Keep-Alive, Detached Worktree, Commit-SHA Pinning.

## Caveats

- Source was read from the `master` branch of the GitHub mirror; that `master` equals the pinned pseudo-version commit is [unverified].
- [unverified] Any stability promise for benchstat CSV; whether benchstat reads `go test -json` directly.
- [unverified] Exact Holm step-down procedure wording (full paper not read); any Go-wiki guidance on correction.
- [unverified] Whether `B.Loop`'s keep-alive depends on the `go.mod` language version.
- [unverified] Any measured variance figure for GitHub-hosted, larger or self-hosted runners; `-latest` label targets are inferred from linked readmes.
- [unverified] Behaviour of `ResetTimer`/`StopTimer` used together with `b.Loop` outside `RunParallel`.
- `p=0.000` rounding and the meaning of an omitted `p=` follow from source, not docs.

## Answers to audit questions

| Question | Answer | Status |
|---|---|---|
| 1. benchstat machine-readable output | `-format csv` (only text, csv); header rows, `<unit>,CI[,vs base,P]`, `~`/`%+.2f%%`, `p=0.xxx n=N`; ragged rows; no stability promise; pin `@v0.0.0-20261117185222-4febdb082b2c` [M] [T] [SA] [MOD] | Confirmed from source; stability unverified |
| 2. Interleaving | Documented advice [BS]; flags [GO]; worktree [WT]; the alternating loop is design | Partly documented |
| 3. Multiple comparisons | benchstat warns ~5% false positives, no correction flag (Holm TODO) [BS] [M]; Bonferroni `α/g` [NIST]; Holm [HOLM] | Confirmed; Holm steps unverified |
| 4. `b.Loop` | Go 1.24+; timer reset on first call and stop at end; once per measurement; keep-alive only in braces with exact `b.Loop()`; no mixing with `b.N`; ResetTimer deletes metrics; no documented `go` directive minimum; current go1.27.4 [TP] [N124] | Confirmed; directive design |
| 5. Hosted-runner noise | VM per job, specs above; no official variance figure | Specs confirmed; variance unverified |
| 6. Action versions | checkout v7.0.1 `3d3c42e…`, setup-go v7.1.0 `d8cbb80…`; full-SHA pinning [SEC] | Confirmed |
| 7. `-json` and format | Result line is an `output` event without `Test` [TJ]; plain `-bench` output is the defined format benchstat reads [FMT] [BS] | Confirmed; JSON input unverified |
