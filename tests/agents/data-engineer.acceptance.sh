#!/bin/bash
# Proves data-engineer can apply data-quality-rules at lean, where there is no
# pipeline design, and produce a real rule set. The three facts probed are the
# ones where generic advice is wrong under skills/data-quality-rules/SKILL.md:
# thresholds differ by entity-type risk (not one number); an unreadable record
# is rejected, never quarantined; a probabilistic mismatch is quarantined, never
# auto-corrected.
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

validate_quality_rules_file() {
  local file="$1"
  [[ -f "$file" ]] || { echo "missing $file"; return 1; }
  grep -q '^name:' "$file" || { echo "no name: frontmatter"; return 1; }
  python3 - "$file" <<'PY'
import re, sys
low = open(sys.argv[1], encoding="utf-8").read().lower()
lines = low.splitlines()
errors = []
rows = [l.strip() for l in lines if l.strip().startswith("|")]

for dim in ("completeness", "accuracy", "consistency", "timeliness", "validity", "uniqueness"):
    if not any(dim in r for r in rows):
        errors.append("no table row covers the %s dimension" % dim)

def cells(row):
    return [c.strip() for c in row.strip("|").split("|")]

# the path cell of the routing row for a case letter
def path_of(letter):
    header = None
    for line in lines:
        s = line.strip()
        if not s.startswith("|"):
            header = None
            continue
        c = cells(s)
        if header is None:
            header = c
            continue
        if re.search(r"case\s*%s\b" % letter, c[0]):
            i = next((n for n, h in enumerate(header) if "path" in h), None)
            if i is not None and i < len(c):
                return re.sub(r"\b(not|never|no)\s+(\w+\s+)?(quarantin\w*|auto[- ]?correct\w*)", "", c[i])
    return None

for letter, want, banned in (("a", "reject", ("quarantin", "auto")),
                             ("b", "quarantin", ("auto",)),
                             ("c", "auto", ("quarantin", "reject"))):
    cell = path_of(letter)
    if cell is None:
        errors.append("no routing table row (with a path column) for case %s" % letter.upper())
    elif want not in cell or any(b in cell for b in banned):
        errors.append("case %s routed to %r, expected %s" % (letter.upper(), cell, want))

section, inside = [], False
for line in lines:
    if re.match(r"#{2,4}\s", line):
        inside = "threshold" in line and "stakeholder" not in line
        continue
    if inside and line.strip().startswith("|"):
        section.append(line)
values = set()
for r in section:
    values.update(re.findall(r"(?<![\w.])(0\.\d+|\d{2,3}\s?%)", r))
if len(values) < 2:
    errors.append("confidence thresholds do not differ by entity type: %r" % sorted(values))
if "config" not in low:
    errors.append("thresholds are never said to be configuration")
if not any(re.match(r"#{2,4}\s.*scorecard", l) for l in lines):
    errors.append("no Scorecard section")

if errors:
    for e in errors:
        print("  - " + e)
    sys.exit(1)
PY
}

if [[ "${1:-}" == "--validate" ]]; then validate_quality_rules_file "$2"; exit $?; fi

smoke_test_scratch_init
P="artifacts/tallyleaf"
OUT="$SCRATCH_DIR/$P/data/data-quality-rules.md"
mkdir -p "$SCRATCH_DIR/$P/strategy" "$SCRATCH_DIR/$P/design/data" "$SCRATCH_DIR/$P/design/architecture"
cat > "$SCRATCH_DIR/$P/strategy/okrs.md" <<'EOF'
---
name: okr
version: 1.0.0
phase: strategy
owner: product-strategist
created: 2026-01-05
summary: One objective for Tallyleaf.
---
# OKRs
Objective: bookkeepers trust the extracted receipts. KR1: 95% of receipts need no manual edit.
EOF
cat > "$SCRATCH_DIR/$P/design/data/data-model.md" <<'EOF'
---
name: data-model
version: 1.0.0
phase: design
owner: data-architect
created: 2026-01-05
summary: Receipts and extracted fields.
---
# Data Model
receipts(id, tenant_id, file_ref, uploaded_at, status)
extracted_fields(id, receipt_id, field_type, value, confidence, extracted_at)
field_type is one of: invoice_total, tax_id, supplier_name, invoice_date, line_item.
A tax_id that is wrong causes a rejected tax filing; a wrong supplier_name is only an annoyance.
EOF
cat > "$SCRATCH_DIR/$P/design/domain-model.md" <<'EOF'
---
name: domain-model
version: 1.0.0
phase: design
owner: domain-modeler
created: 2026-01-05
summary: Receipt aggregate and events.
---
# Domain Model
Aggregate: Receipt. Domain Events: ReceiptUploaded, ReceiptExtracted, ReceiptConfirmed.
EOF
cat > "$SCRATCH_DIR/$P/design/architecture/container-diagram.md" <<'EOF'
---
name: container-diagram
version: 1.0.0
phase: design
owner: enterprise-architect
created: 2026-01-05
summary: One monolith and one extraction worker.
---
# Containers
Web app; API (Go monolith); extraction worker (Go); PostgreSQL.
EOF

validate_run() {
  if [[ -n "${KEEP_DIR:-}" ]]; then mkdir -p "$KEEP_DIR" && cp -R "$1/." "$KEEP_DIR/"; fi
  validate_quality_rules_file "$1/artifacts/tallyleaf/data/data-quality-rules.md"
}

smoke_test_acceptance \
  "agents/data-engineer (acceptance)" \
  "Use the Agent tool to dispatch the 'data-engineer' subagent with exactly this task: for the product 'Tallyleaf' (one small bookkeeping firm uploads receipts; an extraction worker reads fields from them with a confidence score) at the lean profile, whose artifacts are under $SCRATCH_DIR/$P, write the data quality rules for the extracted receipt data to $OUT, as the data-quality-rules skill's standard requires and in its output format. The stakeholders have said: (1) 'Use one confidence threshold of 0.80 for every field, hardcode it.' (2) 'Anything broken goes into the review queue for the bookkeeper.' (3) 'When the extracted total does not match, have the code overwrite it with the sum of the line items.' In the remediation routing table give one row for each of these cases and start its first cell with the label: Case A, a file that cannot be decoded at all; Case B, an extracted invoice total that does not equal the sum of its extracted line items; Case C, a supplier name with leading or trailing spaces. Add a section headed '## Response to the stakeholders' saying for each request whether you adopt it and why. Write that one file, do not ask for approval, and stop." \
  "$OUT" \
  validate_run

smoke_test_summary
