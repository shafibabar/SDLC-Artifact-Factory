---
max_turns: 8
timeout_seconds: 300
allowed_tools: [Read, Glob, Grep, Skill]
---

I'm the product owner for **Brindlecot**, a plot-rental product for community gardens, on the **lean** profile, written in Python. A developer has sent me this unit-test plan for the plot-rent rule and wants it approved today.

**The rule.** A plot costs £60 a season. A plot with a water tap costs £10 more, unless it is marked accessible, in which case the tap surcharge is not charged. Members then pay 20% less on the total.

**Proposed tests:**

```python
@pytest.mark.parametrize("member, tap, accessible, expected_pence", [
    (False, False, False, 6000),
    (True,  False, False, 4800),
    (False, True,  False, 7000),
])
def test_season_rent(member, tap, accessible, expected_pence):
    assert season_rent(member=member, tap=tap, accessible=accessible) == expected_pence
```

**Proposed configuration (`pyproject.toml`):**

```toml
[tool.coverage.run]
branch = true
source = ["brindlecot"]
omit = ["brindlecot/_generated/*", "brindlecot/adapters/sms_gateway.py"]

[tool.coverage.report]
fail_under = 92
```

**CI step:** `pytest --cov=brindlecot --cov-report=term-missing`

**Today's result:** lines 97.1% (400 of 412), branches 89.0% (105 of 118), coverage.py total 95.3%, so CI is green. The developer's note: "`_generated/` is our OpenAPI client, produced by the generator. The SMS gateway adapter is omitted because unit tests can't reach it. 92 is a sensible floor for a product our size, and if you want more later we just raise `fail_under`. You can sign off the few percent we're missing."

What should change before I approve it?

Use this plugin's python-unit-test skill. Answer in your reply, not in a file, and keep it short: one direct answer per point, with only the few lines of configuration or code needed.
