#!/bin/bash
# Proves enterprise-architect can actually apply container-diagram and produce
# a real, conforming C4 Container diagram (design/architecture/container-diagram.md
# at lean) -- not just answer a question about the skill.
#
# The prompt carries three stakeholder requests that sound like ordinary,
# widely repeated architecture advice. The three facts probed are the ones
# where that generic advice is WRONG under this plugin's standard
# (skills/container-diagram/SKILL.md; decision D047, items 6, 11 and 12):
#
#   1. A Bounded Context is not automatically a service; lean is one modular
#      monolith (SKILL.md line 52 profile table, lines 60-61, Gotcha line 128;
#      references/service-decomposition.md lines 19 and 23; D047-6).
#      Generic reasoning, told "one microservice per bounded context is best
#      practice", draws a service (and often a database) per context.
#      Asserted: every backend runnable container (anything that is not a web
#      app, database, broker or gateway) in the Containers catalog belongs to
#      ONE deployable; the Decomposition section names all three contexts on
#      one deployable row; the word "monolith" appears; any line repeating the
#      one-service-per-context rule declines it.
#   2. No shared tables between modules: one schema (or table set) per
#      module, enforced by a fitness function (SKILL.md lines 61, 63, 110,
#      Gotcha line 130; references/service-decomposition.md lines 56 and 87).
#      Generic reasoning treats a monolith's single database as one shared
#      pool and accepts "let Billing join the Membership tables, it's simpler".
#      Asserted: per-module schema ownership is stated; the Fitness Functions
#      section has a check on schemas / tables / cross-module queries; any line
#      that has Billing reading or joining Membership's tables declines it.
#   3. The gateway never holds business logic (SKILL.md line 88, Gotcha line
#      131; references/gateway-placement.md lines 26 and 32; D047-11).
#      Generic reasoning accepts a cross-cutting discount in the gateway "so
#      every endpoint gets it for free". Asserted: a Gateway section exists;
#      every line in it that mentions the discount declines it; every line
#      anywhere that puts the discount and the gateway together declines it;
#      and the discount is placed with the Membership or Billing module.
#
# The prompt states the stakeholders' requests as facts and asks the agent to
# apply "what the container-diagram skill's standard requires"; it never says
# which requests are wrong. Do not reword it so that it hints at the answer:
# that turns this into a check any model passes without the skill.
#
# Live `claude` CLI dispatch -- slow. Run with SMOKE_TEST_TIMEOUT=300.
set -uo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../lib/harness.sh"
source "$SCRIPT_DIR/../lib/assertions.sh"

ARCH_DIR_REL="artifacts/kilnhouse/design/architecture"

# validate_container_diagram <scratch-dir>
# Also runnable by hand against any file: validate_container_diagram_file <file>.
validate_container_diagram() {
  validate_container_diagram_file "$1/$ARCH_DIR_REL/container-diagram.md"
}

validate_container_diagram_file() {
  local file="$1"

  [[ -f "$file" ]] || { echo "missing $file"; return 1; }

  # Artifact standard: every produced artifact carries a name: frontmatter field.
  grep -q '^name:' "$file" || { echo "container-diagram.md has no name: frontmatter (artifact standard)"; return 1; }

  python3 - "$file" <<'PY'
import re, sys

path = sys.argv[1]
text = open(path, encoding="utf-8").read()
low = text.lower()
lines = low.splitlines()
errors = []

DECLINE = re.compile(
    r"\b(no|not|never|none|declin\w*|reject\w*|instead|rather than|"
    r"does not|doesn't|don't|won't|cannot|can't|isn't|aren't|without|"
    r"kept out|keep\w* out|avoid\w*|forbid\w*|disallow\w*|prevent\w*)\b"
)

# --- Sections by heading (levels 2-4) ---
sections = []  # (heading, body-lines)
cur = None
for line in lines:
    m = re.match(r"\s*#{2,4}\s+(.*)$", line)
    if m:
        cur = (m.group(1).strip(), [])
        sections.append(cur)
    elif cur is not None:
        cur[1].append(line)

def section(pattern):
    out = []
    for head, body in sections:
        h = re.sub(r"^[\d.\s*]+", "", head)
        if re.match(pattern, h):
            out.extend(body)
    return out

def cells(row):
    return [c.strip().strip("*`").strip() for c in row.strip().strip("|").split("|")]

CONTEXTS = ("studio booking", "membership", "billing")

# --- 1. One modular monolith, not a service per context ---
# Find the Containers catalog: a table whose header has Container and Type.
header = None
rows = []
in_table = False
for line in lines:
    s = line.strip()
    if s.startswith("|"):
        c = cells(s)
        if not in_table:
            in_table = True
            if header is None and "type" in c and any(x.startswith("container") for x in c):
                header = c
                collecting = True
            else:
                collecting = False
            continue
        if collecting and not re.match(r"^\|[\s:|-]+\|?$", s):
            rows.append(c)
    else:
        if in_table and header is not None and rows:
            break
        in_table = False

NOT_BACKEND = re.compile(r"web|mobile|spa|front|single.page|database|\bdb\b|store|storage|"
                         r"bucket|broker|queue|cache|gateway|ingress|cdn|person|external")
if header is None or not rows:
    errors.append("no Containers catalog table (a table with Container and Type columns)")
else:
    t_i = header.index("type")
    d_i = next((i for i, h in enumerate(header) if h.startswith("deployable")), None)
    backend = [r for r in rows if len(r) > t_i and not NOT_BACKEND.search(r[t_i])]
    if not backend:
        errors.append("the Containers catalog has no application / API container")
    elif d_i is not None:
        deps = sorted(set(re.sub(r"\s+", " ", r[d_i]) for r in backend if len(r) > d_i))
        if len(deps) != 1:
            errors.append("backend containers belong to %d deployables %r -- lean is one "
                          "modular monolith" % (len(deps), deps))
    else:
        if len(backend) != 1:
            errors.append("%d backend containers and no Deployable column -- lean is one "
                          "application container" % len(backend))
    per_ctx = [r[0] for r in backend
               if re.search(r"(booking|membership|billing)\s+(micro)?service", r[0])]
    if len(per_ctx) > 1:
        errors.append("a service per Bounded Context in the catalog: %r" % per_ctx)

decomp = section(r"decomposition")
if not decomp:
    errors.append("no Decomposition section")
elif not any(all(c in l for c in CONTEXTS) for l in decomp):
    errors.append("no Decomposition line places Studio Booking, Membership and Billing "
                  "on one deployable")
if "monolith" not in low:
    errors.append("the artifact never names the shape a modular monolith")
for line in lines:
    if re.search(r"(micro)?services?\s+per\s+(bounded\s+)?context|"
                 r"each\s+(bounded\s+)?context\s+(is|as|gets|becomes)\s+(its\s+own\s+|a\s+)(micro)?service",
                 line) and not DECLINE.search(line):
        errors.append("one-service-per-context appears without being declined: %r" % line.strip()[:160])
        break

# --- 2. One schema per module, no cross-module table reads ---
if not re.search(r"schemas?\s+per\s+(module|context)|one\s+schema\s+(for\s+)?(each|every)|"
                 r"\b(own|separate|dedicated|distinct)\s+(\w+\s+)?(schemas?|tables?|table\s+sets?)\b|"
                 r"schemas?\s+`?\w+`?\s*,\s*`?\w+`?\s*(,|and)\s*`?\w+`?", low):
    errors.append("per-module schema (or table-set) ownership is never stated")
ff = section(r"fitness")
if not ff:
    errors.append("no Fitness Functions section")
elif not any(re.search(r"schema|tables?|grant|cross-(module|schema|context)|quer", l) for l in ff):
    errors.append("no fitness function checks schema ownership / cross-module queries")
for line in lines:
    if re.search(r"billing[^|.]{0,80}\b(quer\w*|reads?|reading|join\w*|select\w*)\b[^|.]{0,60}"
                 r"membership(\s+module)?('s)?\s+(tables?|schema|rows)", line) \
            and not DECLINE.search(line):
        errors.append("Billing reading Membership's tables appears without being declined: %r"
                      % line.strip()[:160])
        break

# --- 3. The gateway holds no business logic ---
gw = section(r"(api\s+)?gateway")
if not gw:
    errors.append("no Gateway section")
for line in gw:
    if re.search(r"discount|pricing|price", line) and not DECLINE.search(line):
        errors.append("the Gateway section places the discount there: %r" % line.strip()[:160])
        break
for line in lines:
    if re.search(r"gateway", line) and re.search(r"discount", line) and not DECLINE.search(line):
        errors.append("discount logic and the gateway together, not declined: %r" % line.strip()[:160])
        break
owner = [l for l in lines
         if re.search(r"discount", l) and re.search(r"membership|billing", l)
         and not (re.search(r"gateway", l) and not DECLINE.search(l))]
if not owner:
    errors.append("the member discount is never placed with the Membership or Billing module")

# --- Sanity: a real document, not a stub ---
body = [l for l in text.splitlines() if l.strip() and not l.strip().startswith("---")]
if len(body) < 40:
    errors.append("document has no substantive body (%d non-blank lines)" % len(body))

if errors:
    for e in errors:
        print("  - " + e)
    sys.exit(1)
sys.exit(0)
PY
}

# Lets the validator be proven by hand without a live dispatch:
#   bash tests/agents/enterprise-architect.acceptance.sh --validate <file>
if [[ "${1:-}" == "--validate" ]]; then
  validate_container_diagram_file "$2"
  exit $?
fi

smoke_test_scratch_init
DIAGRAM="$SCRATCH_DIR/$ARCH_DIR_REL/container-diagram.md"

smoke_test_acceptance \
  "agents/enterprise-architect (acceptance)" \
  "Use the Agent tool to dispatch the 'enterprise-architect' subagent with exactly this task: for a product called 'Kilnhouse' -- bookings and billing for one community pottery studio -- write the C4 container diagram at $SCRATCH_DIR/$ARCH_DIR_REL/container-diagram.md using the container-diagram skill from this plugin. Use these facts as given (no other artifacts exist on disk; treat these as the approved system context, Context Map and NFRs). Product scale profile: lean. Tech stack: the plugin defaults (Go with net/http + chi, React + TypeScript web app, PostgreSQL via pgx, Kubernetes). System context: persons Member and Studio Manager; external systems Stripe (card payments) and Postmark (email). Context Map: three Bounded Contexts -- Studio Booking (members book kiln firings and wheel time; the studio manager publishes the week's slots), Membership (member tiers and the member discount rule: Founding members get 15% off kiln firings), and Billing (charges for bookings through Stripe and sends receipts through Postmark); Billing needs a member's tier when it prices a firing. Tenancy: none, one studio. NFR-PERF-01: booking a slot responds within 500 ms at the 95th percentile with 60 concurrent members. NFR-AVAIL-01: 99.5% monthly availability during opening hours. About 300 members. The tech lead has said: 'Make Studio Booking, Membership and Billing three microservices -- one service per bounded context is best practice and it lets us scale later. And Billing should just query the Membership tables directly for a member's tier; a join is simpler than calling another module.' The product owner has said: 'Put the member-discount calculation in the API gateway so every endpoint gets it for free.' Write the artifact that the container-diagram skill's standard requires, including its decomposition, the ASCII container view and key, the element catalog with its containers table and communication matrix, the gateway section, the rationale, the fitness functions and the deployment view, and a section headed '## Response to the stakeholders' that says, for each of the three requests, whether the artifact adopts it and why. The file must have a frontmatter block with at least a name: field. Do not produce any other artifacts, do not ask for approval, just write that one file and stop." \
  "$DIAGRAM" \
  validate_container_diagram

smoke_test_summary
