# Shared settings for scripts/aws/*.sh (sourced, not run). Week 3: the trainee's own AWS account.
# Same interface as scripts/mm/ and the first-mile scripts/check/: one "PASS ..." / "FAIL ..." line per item, then
# "RESULT PASS <check>" or "RESULT FAIL <check> (<n> failing checks)"; exit 0 only on PASS.
#
# A resource belongs to the trainee when its name starts with $AWS_PREFIX (default tw-mile-<trainee>-; eksctl adds
# its own "eksctl-" in front of stack and role names) OR it carries Owner=<trainee> together with
# Purpose=truewatch-lab-middle-mile or tw-poc=$TW_POC. Resources that tools create without our tags (EKS control-plane
# ENIs, VPC CNI ENIs, CSI volumes, Kubernetes load balancers) are found by the cluster name in their tags or
# description, and the cluster name starts with the prefix. Everything here is read-only (describe/list/get/head).
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
TRAINEE="${TRAINEE:-t01}"
case "$TRAINEE" in *[!a-z0-9]*|"") echo "FAIL TRAINEE must be lowercase letters/digits, got '$TRAINEE'"; exit 2 ;; esac
export TRAINEE
export AWS_PREFIX="${AWS_PREFIX:-tw-mile-$TRAINEE-}"
export PURPOSE="truewatch-lab-middle-mile"
export TW_POC="${TW_POC:-mile-week3}"
export AWS_REGION="${AWS_REGION:-us-east-1}"
export AWS_PAGER=""
FAILS=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; FAILS=$((FAILS + 1)); }
info() { echo "INFO $*"; }
result() {
  if [ "$FAILS" = 0 ]; then echo "RESULT PASS $1"; exit 0; else echo "RESULT FAIL $1 ($FAILS failing checks)"; exit 1; fi
}

# need_aws: the aws CLI is installed and the current credentials answer. Stops the check if not.
need_aws() {
  command -v aws >/dev/null 2>&1 || { fail "aws CLI not on PATH (https://docs.aws.amazon.com/cli/latest/userguide/getting-started-install.html)"; result "$1"; }
  local id
  if ! id=$(aws sts get-caller-identity --region "$AWS_REGION" --output text --query Account 2>&1); then
    fail "AWS credentials do not answer (profile ${AWS_PROFILE:-<none>}): $(printf '%s' "$id" | head -1)"
    result "$1"
  fi
  if [ -n "${EXPECT_ACCOUNT:-}" ] && [ "$id" != "$EXPECT_ACCOUNT" ]; then
    fail "credentials belong to account $id, not EXPECT_ACCOUNT=$EXPECT_ACCOUNT"
    result "$1"
  fi
}

# inventory: one PASS/FAIL line per resource type (scripts/aws/inventory.py), FAIL lines counted here.
inventory() {
  local out
  out=$(python3 -I "$ROOT/scripts/aws/inventory.py")
  printf '%s\n' "$out"
  FAILS=$((FAILS + $(printf '%s\n' "$out" | grep -c '^FAIL' || true)))
}
