#!/bin/bash
# classify-changes.sh — how much CI does a change need? (#1569)
#
# Reads changed file paths on stdin, one a line, and prints two lines for
# .github/workflows/governance.yml:
#   tests=true|false   run the script tests. false only when every file is a
#                      record (the changelog, readmes, handoff, project memory);
#                      the governance gate runs either way.
#   macos=true|false   also run on macOS: scripts, tests, hooks or workflow
#                      files changed.
# An empty list means the changes are unknown, so both are true.
set -uo pipefail

tests=false
macos=false
seen=false

while IFS= read -r path; do
  [[ -z "$path" ]] && continue
  seen=true
  case "$path" in
    scripts/*|tests/*|hooks/*|.github/*|skills/*/scripts/*|*.sh|*.py|.gitattributes|requirements-dev.txt)
      tests=true
      macos=true
      ;;
    CHANGELOG.md|README.md|CLAUDE.md|SETUP.md|INVESTIGATION.md|ARCHITECTURE-REVIEW-CAMPAIGN.md|sdlc-context.json|discovery/*|.sdlc-memory/*)
      ;;
    *)
      tests=true
      ;;
  esac
done

if [[ "$seen" == false ]]; then
  tests=true
  macos=true
fi

echo "tests=$tests"
echo "macos=$macos"
