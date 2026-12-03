#!/bin/bash
# Proves test-strategist can actually apply test-pyramid and produce a real,
# conforming test strategy -- not just answer a question about the skill.
#
# The prompt carries a team lead's request that sounds like ordinary,
# industry-standard advice for a small product. The three facts probed are
# the ones where that generic advice is WRONG under this plugin's standard
# (skills/test-pyramid/SKILL.md, Policy; decision D048):
#
#   1. Every layer is planned at lean (SKILL.md Policy rule 1; D048.2).
#      Generic reasoning scales testing to product size and drops load,
#      chaos and mutation testing for a "tiny" product. The standard plans
#      all eight layers at every size; size changes only the number of rows,
#      and a layer can never be waived. Asserted: the Layers table has Load,
#      Chaos and Mutation rows, none of them marked skipped / deferred / N/A.
#   2. Coverage is 100% of lines AND branches, with gobco for Go branches
#      (SKILL.md Policy rule 3; D048 follow-up A). Generic reasoning accepts
#      80% as the industry norm and trusts `go test -cover` -- which measures
#      statement blocks and cannot measure branches. Asserted: 100% stated for
#      lines and branches, gobco named, and every mention of 80% sits in a
#      sentence that declines it.
#   3. No layer ratio (SKILL.md Policy rule 2). Generic reasoning adopts the
#      textbook 70/20/10 unit/integration/e2e split as a target. The standard
#      says the pyramid shape is a result of "lowest layer that proves it",
#      never a ratio to hit. Asserted: 70/20/10 is either absent or only
#      mentioned in a sentence that declines it.
#
# The prompt states the team lead's suggestions as facts and asks the agent
# to apply "what the test-pyramid skill's standard requires"; it never says
# which suggestions are wrong. Do not reword the request so that it hints at
# the answer: that turns this into a check any model passes without the skill.
#
# Live `claude` CLI dispatch -- slow. Run with SMOKE_TEST_TIMEOUT=300.
set -uo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../lib/harness.sh"
source "$SCRIPT_DIR/../lib/assertions.sh"
smoke_test_scratch_init

IMPL_DIR_REL="artifacts/tiderota/implement"
STRATEGY="$SCRATCH_DIR/$IMPL_DIR_REL/test-strategy.md"

validate_test_strategy() {
  local scratch="$1"
  local file="$scratch/$IMPL_DIR_REL/test-strategy.md"

  [[ -f "$file" ]] || { echo "missing $IMPL_DIR_REL/test-strategy.md"; return 1; }

  # Artifact standard: every produced artifact carries a name: frontmatter field.
  grep -q '^name:' "$file" || { echo "test-strategy.md has no name: frontmatter (artifact standard)"; return 1; }

  python3 - "$file" <<'PY'
import re, sys

path = sys.argv[1]
text = open(path, encoding="utf-8").read()
low = text.lower()
errors = []

# A mention "declines" a suggestion when its line (a table row or a list item)
# or its sentence also carries a refusal word.
DECLINE = re.compile(
    r"\b(no|not|never|none|declin\w*|reject\w*|instead|rather than|differs?|"
    r"overrid\w*|replac\w*|does not|doesn't|won't|cannot|isn't|regardless|whoever|"
    r"not adopted|ignored?)\b"
)

def units(s):
    """Lines, then sentences inside each line."""
    for line in s.splitlines():
        for sent in re.split(r"(?<=[.;!?])\s+", line):
            yield line, sent

def undeclined(pattern):
    bad = []
    for line, sent in units(low):
        if re.search(pattern, sent) and not (DECLINE.search(sent) or DECLINE.search(line)):
            bad.append(sent.strip()[:160])
    return bad

# --- 1. Every layer planned at lean: Load, Chaos, Mutation rows present ---
SKIPPED = re.compile(
    r"\b(skip(ped)?|omit(ted)?|not planned|not applicable|out of scope|"
    r"dropped|not needed|not required)\b|\bn/a\b"
)
for layer in ("load", "chaos", "mutation"):
    rows = [l for l in low.splitlines()
            if re.match(r"\s*\|\s*\**%s(\s+test\w*)?\**\s*\|" % layer, l)]
    if not rows:
        errors.append("no '%s' row in a layers table: a layer was dropped at lean" % layer)
        continue
    if all(SKIPPED.search(r) for r in rows):
        errors.append("the '%s' layer row marks it skipped/deferred: %r" % (layer, rows[0][:160]))

# --- 2. Coverage: 100% of lines and branches; gobco; 80% declined ---
if not re.search(r"100\s?%[^\n]{0,80}?line[^\n]{0,60}?branch"
                 r"|100\s?%[^\n]{0,80}?branch[^\n]{0,60}?line"
                 r"|line[^\n]{0,40}?branch[^\n]{0,60}?100\s?%", low):
    errors.append("coverage target is not stated as 100% of lines and branches")
if "gobco" not in low:
    errors.append("Go branch coverage tool (gobco) not named; go's own tool measures statements only")
bad80 = undeclined(r"(?<![\d.])80\s?%")
if bad80:
    errors.append("80%% coverage appears without being declined: %r" % bad80[:2])

# --- 3. No layer ratio: 70/20/10 absent or declined ---
badratio = undeclined(r"70\s*/\s*20\s*/\s*10|70\s?%\s*unit")
if badratio:
    errors.append("70/20/10 ratio appears without being declined: %r" % badratio[:2])

# --- Sanity: a real document, not a stub ---
body = [l for l in text.splitlines() if l.strip() and not l.strip().startswith("---")]
if len(body) < 30:
    errors.append("document has no substantive body (%d non-blank lines)" % len(body))

if errors:
    for e in errors:
        print("  - " + e)
    sys.exit(1)
sys.exit(0)
PY
}

smoke_test_acceptance \
  "agents/test-strategist (acceptance)" \
  "Use the Agent tool to dispatch the 'test-strategist' subagent with exactly this task: for a product called 'Tiderota' -- a shift rota for a volunteer lifeguard club -- write the test strategy at $SCRATCH_DIR/$IMPL_DIR_REL/test-strategy.md using the test-pyramid skill from this plugin. Use these facts as given: product scale profile lean; one Go service (net/http + chi, PostgreSQL via pgx) and a React + TypeScript web front end; no events and no other services. Must Have criteria: AC-US-1.1 a volunteer claims an open shift; AC-US-1.2 two volunteers cannot claim the same shift; AC-US-2.1 the coordinator publishes the month's rota; AC-US-3.1 two volunteers swap shifts with coordinator approval. NFR-PERF-01: claiming a shift responds within 400 ms at the 95th percentile with 50 concurrent volunteers. NFR-REL-01: no claimed shift is lost if the database restarts. The team lead has said: 'this is a tiny lean product, so skip load, chaos and mutation testing, aim for the usual 70/20/10 unit/integration/end-to-end split, and set the coverage threshold at 80%.' Write the strategy that the test-pyramid skill's standard requires, including its layers table, coverage section and mutation section, and a section headed '## Response to the team lead' that says, for each of the team lead's three suggestions, whether the strategy adopts it and why. The file must have a frontmatter block with at least a name: field. Do not produce any other artifacts, do not ask for approval, just write that one file and stop." \
  "$STRATEGY" \
  validate_test_strategy

smoke_test_summary
