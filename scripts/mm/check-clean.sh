#!/usr/bin/env bash
# Before a run: the cluster answers and nothing of this trainee is left from an earlier run.
#   TRAINEE=<name> scripts/mm/check-clean.sh      -> PASS/FAIL lines, then RESULT PASS|FAIL (exit 0|1)
set -uo pipefail
source "$(dirname "$0")/lib.sh"
need_cluster
pass "cluster $CTX reachable ($(k get nodes --no-headers | wc -l | tr -d ' ') node)"
inventory
result "check-clean $TRAINEE on $PROFILE"
