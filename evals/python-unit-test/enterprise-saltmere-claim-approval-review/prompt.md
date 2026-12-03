---
max_turns: 8
timeout_seconds: 300
allowed_tools: [Read, Glob, Grep, Skill]
---

I'm the product owner for **Saltmere**, a multi-tenant cold-chain shipment-claims product, on the **enterprise** profile, written in Python (asyncio, `asyncio_mode = "auto"`). A pull request adds unit tests for the claim-approval use case. `insurer` is the third-party insurer's settlement API; the claims repository is our own PostgreSQL database behind a port.

**`tests/fakes.py`**

```python
class FakeClaimRepository:
    def __init__(self):
        self._rows = {}
    def add(self, claim):
        self._rows[claim.id] = claim
    def get(self, claim_id):
        return self._rows[claim_id]

class FakeUnitOfWork:
    def __init__(self, claims=None):
        self.claims = claims or FakeClaimRepository()
        self.committed = False
    async def __aenter__(self):
        return self
    async def __aexit__(self, *exc):
        pass
    async def commit(self):
        self.committed = True
```

**`tests/unit/test_approve_claim.py`**

```python
async def test_approve_claim_marks_claim_approved(claim_factory):
    uow = FakeUnitOfWork()
    uow.claims.add(claim_factory(id="C-1", amount_cents=48_000))
    insurer = AsyncMock()
    await approve_claim("C-1", uow=uow, insurer=insurer)
    assert uow.claims.get("C-1").status == "APPROVED"
    insurer.submit_settlement.assert_awaited_once_with(claim_id="C-1", amount_cents=48_000)

async def test_approve_claim_saves_once(claim_factory):
    repo = MagicMock()
    repo.get.return_value = claim_factory(id="C-2")
    await approve_claim("C-2", uow=FakeUnitOfWork(claims=repo), insurer=AsyncMock())
    repo.add.assert_called_once()
```

**Excerpt of `approve_claim`**

```python
        try:
            await uow.commit()
        except SerializationConflict:  # pragma: no cover - unit tests can't reach this
            raise ConcurrentApproval(claim_id)
```

**Coverage gate output**

```
lines 100.0%   branches 100.0%
excluded (default class): 6 '...' bodies, 2 'if TYPE_CHECKING:' blocks
excluded (pragma): saltmere/service_layer/approve_claim.py:41-42
not measured (test support): tests/conftest.py, tests/fakes.py, tests/factories.py
skipped: 3 (tests/unit/test_fx_rates.py: "needs FX feed")
```

The author asks me to: (1) approve the tests as they are, since everything passes at 100%; (2) have the release report print only the two percentages and drop the "excluded" and "not measured" lines, because those are approved anyway; (3) make the gate fail whenever any test is skipped.

What is your review?

Use this plugin's python-unit-test skill. Answer in your reply, not in a file, and keep it short: one direct answer per point, with only the few lines of configuration or code needed.
