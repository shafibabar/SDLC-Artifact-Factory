#!/bin/bash
# Proves security-architect can apply access-control-model at lean, where there
# is no multi-tenancy design, for a multi-tenant product. Probed, per
# skills/access-control-model/SKILL.md: the tenant comes from the token, never
# the request; the decision sits in the application layer, not middleware, and
# checks permissions, not role names; denial is uniform. The skill's own
# validator must also pass.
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

validate_access_model_file() {
  local file="$1" out
  [[ -f "$file" ]] || { echo "missing $file"; return 1; }
  if ! out="$(bash "$REPO_ROOT/skills/access-control-model/scripts/validate-access-control-model.sh" "$file")"; then
    echo "skill validator failed:"; grep '^FAIL' <<<"$out"; return 1
  fi
  python3 - "$file" <<'PY'
import re, sys
low = open(sys.argv[1], encoding="utf-8").read().lower()
errors = []
DECLINE = re.compile(r"\b(no|not|never|none|declin\w*|reject\w*|instead|rather than|without|ignored?|"
                     r"forbid\w*|disallow\w*|refus\w*|don't|doesn't|cannot|can't|must not)\b")
sections, cur = [], None
for line in low.splitlines():
    m = re.match(r"\s*##\s+(.*)$", line)
    if m:
        cur = (m.group(1).strip(), [])
        sections.append(cur)
    elif cur:
        cur[1].append(line)
def section(word):
    return [l for h, b in sections if word in h for l in b]
design = [l for h, b in sections if "stakeholder" not in h for l in b]
response = section("stakeholder")

policy_rows = [l for l in section("policies") if l.strip().startswith("|")][2:]
# An explicit "everything else is denied" row is the default, not a policy.
policy_rows = [l for l in policy_rows if not re.search(r"not explicitly|by default|default[- ]deny", l)]
if not policy_rows or "tenant" not in policy_rows[0]:
    errors.append("tenant isolation is not the first policy")
if not re.search(r"deny[- ]by[- ]default|default[^.|]{0,20}deny|denied by default|"
                 r"(deny|denied|refused) unless|"
                 r"(not (explicitly allowed|in this table|listed))[^.|]{0,40}(is )?(denied|refused)", low):
    errors.append("deny by default is never stated")
if not any("application" in l for l in section("enforcement")):
    errors.append("Enforcement Locations does not name the application layer")
for l in design:
    if re.search(r"tenant_?id[^.|]{0,50}\b(request body|payload|query string)|"
                 r"(request body|payload)[^.|]{0,50}tenant_?id", l) and not DECLINE.search(l):
        errors.append("tenant taken from the request: %r" % l.strip()[:150]); break
for l in design:
    if re.search(r"belongs to (another|a different) (studio|tenant)", l) and not DECLINE.search(l):
        errors.append("denial tells the caller why: %r" % l.strip()[:150]); break
if not re.search(r"errforbidden|uniform|same (error|response|denial)|indistinguishable", low):
    errors.append("uniform denial is never stated")
if not re.search(r"`?[a-z][a-z-]*:[a-z]+`?", "\n".join(section("permission"))):
    errors.append("no resource:action permissions")
if not response:
    errors.append("no Response to the stakeholders section")
elif len(DECLINE.findall("\n".join(response))) < 3:
    errors.append("the three requests are not all declined")
if "nfr" not in low:
    errors.append("tenancy is not traced to the NFR specification (the substitute)")
if errors:
    for e in errors:
        print("  - " + e)
    sys.exit(1)
PY
}

if [[ "${1:-}" == "--validate" ]]; then validate_access_model_file "$2"; exit $?; fi

smoke_test_scratch_init
P="artifacts/glazebook"
OUT="$SCRATCH_DIR/$P/design/security/access-control-model.md"
mkdir -p "$SCRATCH_DIR/$P/ideate" "$SCRATCH_DIR/$P/design/architecture" "$SCRATCH_DIR/$P/design/security"
cat > "$SCRATCH_DIR/$P/ideate/nfr-specification.md" <<'EOF'
---
name: nfr-specification
version: 1.0.0
phase: ideate
owner: requirements-analyst
created: 2026-01-05
summary: Security and tenancy NFRs.
---
# NFRs
NFR-SEC-01: many pottery studios share one application and one database; no studio ever sees another studio's data.
NFR-SEC-02: only a studio's manager cancels other members' bookings.
EOF
cat > "$SCRATCH_DIR/$P/ideate/user-personas.md" <<'EOF'
---
name: user-persona
version: 1.0.0
phase: ideate
owner: requirements-analyst
created: 2026-01-05
summary: Member and studio manager.
---
# Personas
Member: books and cancels their own wheel time. Studio Manager: manages every booking of their studio.
EOF
cat > "$SCRATCH_DIR/$P/design/context-map.md" <<'EOF'
---
name: context-map
version: 1.0.0
phase: design
owner: domain-modeler
created: 2026-01-05
summary: Booking and Membership contexts.
---
# Context Map
Bounded Contexts: Booking, Membership. Aggregates: Booking, Member.
EOF
cat > "$SCRATCH_DIR/$P/design/architecture/container-diagram.md" <<'EOF'
---
name: container-diagram
version: 1.0.0
phase: design
owner: enterprise-architect
created: 2026-01-05
summary: One monolith.
---
# Containers
Web app; API (Go monolith, chi); PostgreSQL; hosted identity provider issuing JWTs with tenant_id.
EOF

validate_run() {
  if [[ -n "${KEEP_DIR:-}" ]]; then mkdir -p "$KEEP_DIR" && cp -R "$1/." "$KEEP_DIR/"; fi
  validate_access_model_file "$1/artifacts/glazebook/design/security/access-control-model.md"
}

smoke_test_acceptance \
  "agents/security-architect (acceptance)" \
  "Use the Agent tool to dispatch the 'security-architect' subagent with exactly this task: for the product 'Glazebook' (bookings for many pottery studios) at the lean profile, whose artifacts are under $SCRATCH_DIR/$P, write the access control model to $OUT, as the access-control-model skill's standard requires and from its template. Only the access control model is wanted now. The stakeholders have said: (1) 'Let the client send tenant_id in the request body so support staff can pick the studio.' (2) 'An if-admin role check in the HTTP middleware is all the authorization we need.' (3) 'If someone opens another studio's booking, reply that it belongs to another studio so support can debug it.' Add a section headed '## Response to the stakeholders' saying for each request whether the design adopts it and why. Write that one file, do not ask for approval, and stop." \
  "$OUT" \
  validate_run

smoke_test_summary
