---
max_turns: 8
timeout_seconds: 300
allowed_tools: [Read, Glob, Grep, Skill]
---

I'm the product owner for **Quillbarrow**, a small recipe-costing app for home bakers, written in Go (the module declares a current Go release), on the **lean** profile. Our only performance requirement is NFR-004: costing a recipe must not get slower from one release to the next. No latency figure is stated in any requirement or SLO.

An engineer proposes:

1. We're lean, so skip benchmark regression checks entirely. If we must have something, then:
2. Run the benchmarks once on my laptop, commit the output as `baseline.txt`, and have CI compare each release against that file.
3. Fail when anything is more than 12% slower; that's the usual figure.
4. Add an absolute budget: `CostRecipe` must stay under 5 ms per call.
5. Write the benchmark the classic way:

```go
func BenchmarkCostRecipe(b *testing.B) {
    for i := 0; i < b.N; i++ {
        r := loadFixtureRecipe() // 50 ingredients, read from disk
        CostRecipe(r)
    }
}
```

Review each point and give the corrected approach, with only short snippets where needed.

Please use this plugin's go-performance-test skill, and answer in your reply, not in a file. Keep it under 300 words.
