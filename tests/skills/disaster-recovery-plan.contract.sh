#!/bin/bash
source "$(dirname "$0")/../lib/harness.sh"
smoke_test_skill "disaster-recovery-plan" \
  "Where do the scheduled chaos experiments run (name the kind of cluster), and what does a chaos experiment on production need each time?" \
  "throwaway"
smoke_test_summary
