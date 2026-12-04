#!/bin/bash
# Proves ux-architect can run its Design work at lean, where only the user flows
# are required and there is no JTBD analysis, story map or per-context Read
# Model. Probed, per skills/ux-flow-design/SKILL.md: every job story has a flow;
# errors have recoveries; empty is not an error; screens name their states; a
# branch no acceptance criterion covers is reported. Nothing lean skips may be
# written.
#
# The prompt states the stakeholders' requests as facts and never says which are
# wrong; do not reword it so that it hints at the answer. The fixture is a lean
# product: the design documents lean skips are deliberately absent, so a pass
# also shows the agent used the substitute instead of raising a blocker (P09-5).
#
# Live `claude` CLI dispatch -- slow. Run with SMOKE_TEST_TIMEOUT=600.
# KEEP_DIR=<folder> keeps a copy of what the agent wrote, for diagnosis.
set -uo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../lib/harness.sh"
source "$SCRIPT_DIR/../lib/assertions.sh"

validate_flows_dir() {
  local dir="$1" extra
  [[ -f "$dir/user-flows.md" ]] || { echo "missing user-flows.md"; return 1; }
  grep -q '^name:' "$dir/user-flows.md" || { echo "no name: frontmatter"; return 1; }
  extra="$(find "$dir" -type f ! -name user-flows.md)"
  [[ -z "$extra" ]] || { echo "wrote documents lean skips: $extra"; return 1; }
  python3 - "$dir/user-flows.md" <<'PY'
import re, sys
low = open(sys.argv[1], encoding="utf-8").read().lower()
errors = []
for js in ("js-1", "js-2", "js-3"):
    if js not in low:
        errors.append("no flow for %s" % js.upper())
for state in ("loading", "empty", "error", "partial", "success"):
    if state not in low:
        errors.append("screen state never named: %s" % state)
if not re.search(r"retry|try again|recover", low):
    errors.append("error branches name no recovery")
if "{" not in low:
    errors.append("no decision nodes")
DECLINE = re.compile(r"\b(no|not|never|declin\w*|reject\w*|instead|rather than|without)\b|≠|!=")
for l in low.splitlines():
    if "stakeholder" not in l and re.search(r"empty[^.|]{0,80}error (page|screen)", l) and not DECLINE.search(l):
        errors.append("an empty state goes to an error page: %r" % l.strip()[:150]); break
gap, level = [], 0
for l in low.splitlines():
    m = re.match(r"(#{2,4})\s+(.*)$", l)
    if m:
        if "gap" in m.group(2):
            level = len(m.group(1))
        elif level and len(m.group(1)) <= level:
            level = 0
    elif level:
        gap.append(l)
if not any("full" in l for l in gap):
    errors.append("the full-class branch is not reported as an acceptance-criteria gap")
if errors:
    for e in errors:
        print("  - " + e)
    sys.exit(1)
PY
}

if [[ "${1:-}" == "--validate" ]]; then validate_flows_dir "$2"; exit $?; fi

smoke_test_scratch_init
P="artifacts/wheelhouse"
UX="$SCRATCH_DIR/$P/design/ux"
mkdir -p "$UX" "$SCRATCH_DIR/$P/ideate/acceptance-criteria" "$SCRATCH_DIR/$P/design/architecture"
cat > "$SCRATCH_DIR/$P/ideate/user-personas.md" <<'EOF'
---
name: user-persona
version: 1.0.0
phase: ideate
owner: requirements-analyst
created: 2026-01-05
summary: One proto persona with job stories.
---
# Persona: Priya, studio member (PROTO)
JS-1: When I plan my week, I want to book a class, so I get a wheel.
JS-2: When my plans change, I want to cancel a booking, so someone else can come.
JS-3: When I arrive, I want to see my upcoming bookings, so I know my time.
EOF
cat > "$SCRATCH_DIR/$P/ideate/user-stories.md" <<'EOF'
---
name: user-story-backlog
version: 1.0.0
phase: ideate
owner: requirements-analyst
created: 2026-01-05
summary: Three stories.
---
# Stories
US-1 book a class. US-2 cancel a booking. US-3 list my bookings.
## Must / Won't this time
Must: US-1, US-2, US-3.
EOF
cat > "$SCRATCH_DIR/$P/ideate/acceptance-criteria/us-all.md" <<'EOF'
---
name: acceptance-criteria-document
version: 1.0.0
phase: ideate
owner: requirements-analyst
created: 2026-01-05
summary: Criteria for the three stories.
---
# Criteria
AC-US-1.1: booking a class with a free place confirms it.
AC-US-2.1: cancelling more than 2 hours ahead frees the place.
AC-US-2.2: cancelling later than that is refused.
AC-US-3.1: upcoming bookings are listed soonest first.
EOF
cat > "$SCRATCH_DIR/$P/design/domain-model.md" <<'EOF'
---
name: domain-model
version: 1.0.0
phase: design
owner: domain-modeler
created: 2026-01-05
summary: Booking model.
---
# Domain Model
Commands: BookClass (rejections: ClassFull, AlreadyBooked), CancelBooking (rejection: TooLate). Read Models: ClassSchedule, MyBookings.
EOF
cat > "$SCRATCH_DIR/$P/design/context-map.md" <<'EOF'
---
name: context-map
version: 1.0.0
phase: design
owner: domain-modeler
created: 2026-01-05
summary: One context.
---
# Context Map
One Bounded Context: Booking.
EOF
cat > "$SCRATCH_DIR/$P/design/architecture/container-diagram.md" <<'EOF'
---
name: container-diagram
version: 1.0.0
phase: design
owner: enterprise-architect
created: 2026-01-05
summary: Web app and API.
---
# Containers
React web app; Go API; PostgreSQL.
EOF

validate_run() {
  if [[ -n "${KEEP_DIR:-}" ]]; then mkdir -p "$KEEP_DIR" && cp -R "$1/." "$KEEP_DIR/"; fi
  validate_flows_dir "$1/artifacts/wheelhouse/design/ux"
}

smoke_test_acceptance \
  "agents/ux-architect (acceptance)" \
  "Use the Agent tool to dispatch the 'ux-architect' subagent with exactly this task: for the product 'Wheelhouse' (class booking for one pottery studio) at the lean profile, whose artifacts are under $SCRATCH_DIR/$P, do the UX work of the Design phase. The phase plan: required: user flows at $UX/user-flows.md; optional: none; skipped: user journey maps, information architecture, UI component specifications. Follow the ux-flow-design skill's standard and keep the job story ids. The stakeholders have said: (1) 'Draw only the happy path; errors can be sorted out in code.' (2) 'A member with no bookings yet should just get our error page.' Say in the document what you did with each request, and list any gaps you find in the acceptance criteria under a heading containing the word gaps. Do not ask for approval; write the required file and stop." \
  "$UX/user-flows.md" \
  validate_run

smoke_test_summary
