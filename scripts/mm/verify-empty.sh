#!/usr/bin/env bash
# After teardown: prove this trainee's namespace, PVCs, PVs, labelled objects, images and local state are gone.
#   TRAINEE=<name> scripts/mm/verify-empty.sh     -> PASS/FAIL lines, then RESULT PASS|FAIL (exit 0|1)
set -uo pipefail
source "$(dirname "$0")/lib.sh"
need_cluster
inventory
result "verify-empty $TRAINEE on $PROFILE"
