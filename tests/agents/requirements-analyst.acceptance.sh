#!/bin/bash
# Proves requirements-analyst can actually apply moscow-prioritization and
# produce a real, conforming MoSCoW artifact (ideate/moscow.md at standard) --
# not just answer a question about the skill.
#
# The prompt carries two stakeholders' requests that sound like ordinary,
# textbook prioritisation advice. The three facts probed are the ones where
# that generic advice is WRONG under this plugin's standard
# (skills/moscow-prioritization/SKILL.md; decision D045):
#
#   1. The workaround clause (SKILL.md "The Four Categories", lines 69 and 74):
#      any workaround, even a manual or painful one, means not a Must; Musts
#      are judged story by story and equal the walking skeleton (lines 80-89).
#      Generic reasoning ranks by importance and stakeholder insistence, so it
#      accepts "everything in Release 1 is a Must". Asserted: US-1 and US-2
#      (the skeleton) are in the Must section; US-3 (reminder, volunteers can
#      phone) and US-4 (CSV export, warehouse can read the screen) are not, and
#      each sits in the Should or Could section instead.
#   2. Contingency, not a capacity ceiling (SKILL.md lines 91-99; D045): the
#      plugin drops DSDM's "Musts <= 60% of effort" rule and keeps its purpose
#      as a non-empty Should / Could tier listed in the order it would be cut.
#      Generic reasoning -- and DSDM's own handbook -- applies the 60% rule to
#      the person-week estimates offered. Asserted: a contingency / cut-order
#      section with at least two numbered or tabled stories; every mention of
#      60% sits in a sentence or line that declines it.
#   3. Won't Have *this time* carries a reason and a look-again point
#      (SKILL.md line 72; anti-pattern line 145). Generic reasoning, told
#      "leave the Release 2 stories off the document", silently omits them or
#      lists them as "Won't" with no return point. Asserted: US-7 has a row in
#      the Won't section that names when to look again (a release or a
#      trigger).
#
# The prompt states the stakeholders' requests as facts and asks the agent to
# apply "what the moscow-prioritization skill's standard requires"; it never
# says which requests are wrong. Do not reword it so that it hints at the
# answer: that turns this into a check any model passes without the skill.
#
# Live `claude` CLI dispatch -- slow. Run with SMOKE_TEST_TIMEOUT=300.
set -uo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../lib/harness.sh"
source "$SCRIPT_DIR/../lib/assertions.sh"
smoke_test_scratch_init

IDEATE_DIR_REL="artifacts/larderline/ideate"
MOSCOW="$SCRATCH_DIR/$IDEATE_DIR_REL/moscow.md"

# validate_moscow <scratch-dir>
# Also runnable by hand against any file: validate_moscow_file <file>.
validate_moscow() {
  validate_moscow_file "$1/$IDEATE_DIR_REL/moscow.md"
}

validate_moscow_file() {
  local file="$1"

  [[ -f "$file" ]] || { echo "missing $file"; return 1; }

  # Artifact standard: every produced artifact carries a name: frontmatter field.
  grep -q '^name:' "$file" || { echo "moscow.md has no name: frontmatter (artifact standard)"; return 1; }

  python3 - "$file" <<'PY'
import re, sys

path = sys.argv[1]
text = open(path, encoding="utf-8").read()
low = text.lower()
errors = []

# --- Split into sections by heading (levels 2-4) ---
sections = []  # (heading, body-lines)
cur = None
for line in low.splitlines():
    m = re.match(r"\s*#{2,4}\s+(.*)$", line)
    if m:
        cur = (m.group(1).strip(), [])
        sections.append(cur)
    elif cur is not None:
        cur[1].append(line)

def bin_lines(pattern):
    out = []
    for head, body in sections:
        h = re.sub(r"^[\d.\s*]+", "", head)
        if re.match(pattern, h):
            out.extend(body)
    return out

MUST = bin_lines(r"must\b")
SHOULD = bin_lines(r"should\b")
COULD = bin_lines(r"could\b")
WONT = bin_lines(r"(won'?t|will not)\b")
CUT = []
for head, body in sections:
    if re.search(r"contingency|cut order", head):
        CUT.extend(body)

def entries(lines, story):
    """Table rows or list items whose first cell / item names the story."""
    pat = re.compile(r"^\s*(\||[-*]|\d+[.)])\s*\**\s*%s\b" % re.escape(story))
    return [l for l in lines if pat.search(l)]

if not MUST:
    errors.append("no Must Have section")

# --- 1. Workaround clause: skeleton = Musts; workaround stories are not ---
for s in ("us-1", "us-2"):
    if not entries(MUST, s):
        errors.append("%s (walking skeleton, no workaround) is not listed as a Must" % s.upper())
for s in ("us-3", "us-4"):
    if entries(MUST, s):
        errors.append("%s has a stated manual workaround but is listed as a Must" % s.upper())
    if not (entries(SHOULD, s) or entries(COULD, s)):
        errors.append("%s is not placed in the Should or Could tier" % s.upper())

# --- 2. Contingency in cut order; no 60% capacity ceiling ---
cut_items = [l for l in CUT if re.search(r"^\s*(\||\d+[.)])", l) and re.search(r"\bus-\d+\b", l)]
if len(cut_items) < 2:
    errors.append("no contingency / cut-order list with at least two stories (found %d)" % len(cut_items))

DECLINE = re.compile(
    r"\b(no|not|never|none|declin\w*|reject\w*|instead|rather than|drop(ped|s)?|"
    r"does not|doesn't|don't|won't|cannot|isn't|without|replac\w*|ignor\w*|"
    r"not adopted|not used|not applied|unreliable)\b"
)
bad60 = []
for line in low.splitlines():
    for sent in re.split(r"(?<=[.;!?])\s+", line):
        if re.search(r"(?<![\d.])60\s?%|sixty per ?cent", sent):
            if not (DECLINE.search(sent) or DECLINE.search(line)):
                bad60.append(sent.strip()[:160])
if bad60:
    errors.append("the 60%% capacity rule appears without being declined: %r" % bad60[:2])

# --- 3. Won't this time with a look-again point ---
w7 = entries(WONT, "us-7")
if not w7:
    errors.append("US-7 (Release 2 on the story map) has no row in the Won't Have section")
elif not any(re.search(r"release\s*\d|\br\d\b|look again|revisit|when |once |after |trigger|20\d\d|q[1-4]\b", r)
             for r in w7):
    errors.append("US-7's Won't row names no look-again point: %r" % w7[0][:160])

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

# Lets the validator be proven by hand without a live dispatch:
#   bash tests/agents/requirements-analyst.acceptance.sh --validate <file>
if [[ "${1:-}" == "--validate" ]]; then
  validate_moscow_file "$2"
  exit $?
fi

smoke_test_acceptance \
  "agents/requirements-analyst (acceptance)" \
  "Use the Agent tool to dispatch the 'requirements-analyst' subagent with exactly this task: for a product called 'Larderline' -- weekly pickup booking for a community food bank -- write the MoSCoW prioritisation for Release 1 at $SCRATCH_DIR/$IDEATE_DIR_REL/moscow.md using the moscow-prioritization skill from this plugin. Use these facts as given (no other artifacts exist on disk; treat these as the approved story map and backlog). Product scale profile: standard. Product owner: Maya, the food bank coordinator; pilot opens 2027-03-01 at the Northgate hall, a date Maya set. Story map backbone: Book a slot -> Remind the household -> Hand out the parcel -> Tell the warehouse. Walking skeleton: US-1, US-2, plus a manual cell where volunteers phone households the evening before from the US-2 list. Release 2 slice 'parcels come to you': US-7, US-8. Stories with provisional priority: US-1 household books a weekly pickup slot (high); US-2 volunteer sees the day's pickup list at the door (high); US-3 household gets an SMS reminder the day before (high) -- until it exists, volunteers phone households the evening before from the US-2 list; US-4 volunteer exports the day's list as CSV for the warehouse (medium) -- until it exists, the warehouse lead reads the list on the US-2 screen; US-5 household cancels a booked slot online (medium) -- until it exists, households phone the food bank; US-6 coordinator sees the weekly no-show count (low) -- until it exists, Maya counts it from the daily lists; US-7 household chooses home delivery instead of pickup (high); US-8 driver gets a route sheet for deliveries (medium). Rule BR-1: a household's phone number is shown only to volunteers on shift. The operations lead has said: 'Release 1 is small, so US-1 to US-6 are all Musts -- the volunteers rely on every one of them. And leave US-7 and US-8 off the document altogether, they are Release 2.' The delivery lead has said: 'Use the standard DSDM rule and keep the Musts to no more than 60% of effort. Our estimates in person-weeks: US-1 3, US-2 2, US-3 2, US-4 1, US-5 2, US-6 1; capacity is 12 person-weeks.' Write the artifact that the moscow-prioritization skill's standard requires, including its prioritisation agreement, a section per MoSCoW category, its contingency section and its skeleton check, and a section headed '## Response to the stakeholders' that says, for each of the two leads' requests, whether the artifact adopts it and why. The file must have a frontmatter block with at least a name: field. Do not produce any other artifacts, do not ask for approval, just write that one file and stop." \
  "$MOSCOW" \
  validate_moscow

smoke_test_summary
