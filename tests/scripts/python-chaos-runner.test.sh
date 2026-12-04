#!/bin/bash
# Smoke test for python-chaos-test's copy of run-chaos-experiment.sh, the runner and target guard. Needs no
# Docker, Go, pytest, Toxiproxy or cluster. The full cases run once, against go-chaos-test's copy
# (tests/scripts/run-chaos-experiment.test.sh); tests/scripts/python-chaos-copies.test.sh holds the two programs
# identical from `set -uo pipefail` down, so this only shows that the copy starts, refuses, passes and removes.
set -uo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CHAOS_TEST_SKILL=python-chaos-test CHAOS_TEST_SMOKE=1 exec bash "$SCRIPT_DIR/run-chaos-experiment.test.sh"
