#!/usr/bin/env bash
# Week 4 (chapters 16-20): the week-3 AWS layer as Terraform. This wrapper only adds what Terraform itself does not
# know: where the state lives, which account and trainee, the kubeconfig, what must go before `terraform destroy`
# (the in-cluster stack, so the CSI driver deletes the Kafka volume while it still runs; chapter 19 before 17),
# and the leftover sweep and verify-empty after it.
#   TRAINEE=<you> AWS_PROFILE=<p> [EXPECT_ACCOUNT=<12 digits>] scripts/tf/tf.sh init    <16|17|18|19>
#   TRAINEE=<you> AWS_PROFILE=<p> scripts/tf/tf.sh plan    <16|17|18|19>   # read-only; exit 2 = changes (drift)
#   TRAINEE=<you> AWS_PROFILE=<p> scripts/tf/tf.sh apply   <16|17|18|19>   # shows the plan, asks yes
#   TRAINEE=<you> AWS_PROFILE=<p> scripts/tf/tf.sh destroy <16|17|18|19>   # re-runnable after a break; 17 needs no TrueWatch key
#   TRAINEE=<you> AWS_PROFILE=<p> scripts/tf/tf.sh state   <16|17|18|19>   # terraform state list
#   TRAINEE=<you> AWS_PROFILE=<p> scripts/tf/tf.sh join    <marker>        # chapter 19: probe + flow-log join
# Chapter 18 (TrueWatch monitor) needs TRUEWATCH_ACCESS_TOKEN and TF_VAR_truewatch_end_point in the environment,
# read from TW_TF_ENV_FILE=<file outside the repository> when set; nothing is printed or stored.
# State: .tools/run/tf-<you>/c<NN>.tfstate (local, git-ignored, mode 0700 directory). Providers: one shared cache in
# .tools/tf-plugin-cache, versions pinned by each chapter's committed .terraform.lock.hcl.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
TRAINEE="${TRAINEE:-t01}"
case "$TRAINEE" in *[!a-z0-9]*|"") echo "FAIL TRAINEE must be lowercase letters/digits, got '$TRAINEE'"; exit 2 ;; esac
export AWS_REGION="${AWS_REGION:-us-east-1}" AWS_PAGER=""
export PATH="$ROOT/.tools/bin:$PATH"          # kubectl from scripts/mm/fetch-kubectl.sh, as in scripts/mm/lib.sh
TF="${TERRAFORM:-terraform}"
TF_PIN="${TF_PIN:-1.15}"                      # the chapters say required_version ~> 1.15
PURPOSE="truewatch-lab-middle-mile"; TW_POC="mile-week4"
CMD="${1:-}"; CH="${2:-}"
# apply and destroy show the plan and ask for yes. TF_YES=1 (a run without a terminal): apply takes the plan saved by
# `plan`, destroy does not ask
ASK=(-input=true); [ "${TF_YES:-}" != 1 ] || ASK=(-input=false -auto-approve)
die() { echo "FAIL $*"; exit 1; }
t0=$(date +%s); step() { echo "INFO [$(( $(date +%s) - t0 )) s] $*"; }

STATE_DIR="$ROOT/.tools/run/tf-$TRAINEE"
AWS_RUN="$ROOT/.tools/run/aws-$TRAINEE"; KCFG="$AWS_RUN/kubeconfig"
export TF_PLUGIN_CACHE_DIR="$ROOT/.tools/tf-plugin-cache" TF_IN_AUTOMATION=1
export TF_VAR_trainee="$TRAINEE" TF_VAR_region="$AWS_REGION" TF_VAR_expect_account="${EXPECT_ACCOUNT:-}"

chdir_ch() {  # chapter -> its root, data dir and state file
  case "$1" in 16|17|18|19) ;; *) echo "FAIL chapter must be 16, 17, 18 or 19 (chapter 20 destroys 19, 18, 17), got '$1'"; exit 2 ;; esac
  DIR="$ROOT/terraform/ch$1"; STATE="$STATE_DIR/c$1.tfstate"
  export TF_DATA_DIR="$ROOT/.tools/tf/$TRAINEE/ch$1"
}
tf() { (cd "$DIR" && "$TF" "$@"); }
count_state() {  # managed resource instances in a chapter's local state file (0 when there is none); read as JSON,
  # so it works whether or not that chapter's working directory is initialised
  python3 -I -c 'import json,os,sys
p=sys.argv[1]
if not os.path.exists(p): print(0); sys.exit()
s=json.load(open(p))
print(sum(len(r.get("instances",[])) for r in s.get("resources",[]) if r.get("mode")=="managed"))' "$STATE_DIR/c$1.tfstate"
}
need_tf() {
  command -v "$TF" >/dev/null || die "terraform not found (https://developer.hashicorp.com/terraform/install)"
  local v; v=$("$TF" version -json 2>/dev/null | python3 -I -c 'import json,sys; print(json.load(sys.stdin)["terraform_version"])') \
    || die "terraform version unreadable"
  case "$v" in "$TF_PIN".*|1.1[6-9].*) ;; *) die "terraform $v; the chapters need ~> $TF_PIN" ;; esac
}
need_aws() {
  local acct
  acct=$(aws --region "$AWS_REGION" sts get-caller-identity --output text --query Account) || die "AWS credentials do not answer"
  [ -z "${EXPECT_ACCOUNT:-}" ] || [ "$acct" = "$EXPECT_ACCOUNT" ] || die "account is not EXPECT_ACCOUNT"
}
tw_env() {  # chapter 18: token and endpoint from a file outside the repository, never echoed
  if [ -n "${TW_TF_ENV_FILE:-}" ]; then
    case "$(cd "$(dirname "$TW_TF_ENV_FILE")" && pwd)/" in "$ROOT"/*) die "TW_TF_ENV_FILE must be outside the repository" ;; esac
    set -a; . "$TW_TF_ENV_FILE"; set +a
  fi
  [ -n "${TRUEWATCH_ACCESS_TOKEN:-}" ] || die "chapter 18 needs TRUEWATCH_ACCESS_TOKEN (TW_TF_ENV_FILE=<file>)"
  [ -n "${TF_VAR_truewatch_end_point:-}" ] || die "chapter 18 needs TF_VAR_truewatch_end_point"
}
kubeconfig() {
  mkdir -p "$AWS_RUN"; chmod 0700 "$AWS_RUN"
  aws --region "$AWS_REGION" eks update-kubeconfig --name "tw-mile-$TRAINEE-c$1" --kubeconfig "$KCFG" >/dev/null
  step "kubeconfig $KCFG (cluster tw-mile-$TRAINEE-c$1)"
}

init() {
  chdir_ch "$CH"; need_tf
  mkdir -p "$STATE_DIR" "$TF_PLUGIN_CACHE_DIR"; chmod 0700 "$STATE_DIR"
  tf init -input=false -lockfile=readonly -backend-config="path=$STATE"
}
plan() {
  chdir_ch "$CH"; need_tf
  if [ "$CH" = 18 ]; then tw_env; else need_aws; fi
  local rc=0; rm -f "$STATE_DIR/c$CH.tfplan"; tf plan -input=false -detailed-exitcode -out="$STATE_DIR/c$CH.tfplan" || rc=$?
  case "$rc" in 0) echo "RESULT PASS plan c$CH: no changes" ;; 2) echo "RESULT CHANGES plan c$CH (exit 2)"; exit 2 ;;
    *) echo "RESULT FAIL plan c$CH"; exit 1 ;; esac
}
apply() {
  chdir_ch "$CH"; need_tf
  if [ "$CH" = 18 ]; then tw_env; else need_aws; fi
  case "$CH" in 16|17) command -v "${KUBECTL:-kubectl}" >/dev/null || die "kubectl not found: run scripts/mm/fetch-kubectl.sh" ;; esac
  [ "$CH" != 17 ] || { source "$ROOT/scripts/arch.sh"; need_arm64 "chapter 17"; }
  [ "$CH" != 19 ] || [ "$(count_state 17)" -gt 0 ] || die "chapter 19 needs the chapter-17 cluster: scripts/tf/tf.sh apply 17"
  [ "$CH" != 16 ] || [ "$(count_state 17)" = 0 ] || die "chapter 17 is still applied; one cluster at a time"
  if [ "${TF_YES:-}" = 1 ]; then   # no question asked, so only the plan that was made (and read) before; terraform refuses a stale one
    [ -f "$STATE_DIR/c$CH.tfplan" ] || die "TF_YES=1 applies a saved plan only: run scripts/tf/tf.sh plan $CH and read it first"
    tf apply -input=false "$STATE_DIR/c$CH.tfplan"; rm -f "$STATE_DIR/c$CH.tfplan"
  else tf apply -input=true; fi
  step "apply c$CH finished"
  case "$CH" in 16|17) kubeconfig "$CH"; KUBECONFIG="$KCFG" "${KUBECTL:-kubectl}" get nodes -o wide ;; esac
}
in_cluster_down() {  # before destroy 17: delete the namespace, so the CSI driver deletes the Kafka volume. Best effort: a
  # half-finished earlier destroy (nodes or cluster already gone) must not block the rest; the sweep below takes the volume
  local out n
  [ -f "$KCFG" ] || { step "no kubeconfig $KCFG: in-cluster teardown skipped; leftover volumes are deleted below"; return 0; }
  if ! out=$(aws --region "$AWS_REGION" eks describe-cluster --name "tw-mile-$TRAINEE-c17" --output json 2>&1); then
    grep -q ResourceNotFound <<<"$out" || die "describe-cluster tw-mile-$TRAINEE-c17: $out"
    step "cluster tw-mile-$TRAINEE-c17 is already gone: in-cluster teardown skipped"; return 0
  fi
  # 60 s limit from outside: kubectl retries for minutes when the API server does not answer, whatever --request-timeout says
  n=$(KUBECONFIG="$KCFG" python3 -I -c 'import subprocess,sys; sys.exit(subprocess.run(sys.argv[2:], timeout=int(sys.argv[1])).returncode)' \
        "${KUBECTL_LIMIT:-60}" "${KUBECTL:-kubectl}" get nodes --no-headers 2>/dev/null | grep -c . || true)
  [ "$n" -gt 0 ] || { step "no node answers: in-cluster teardown skipped; leftover volumes are deleted below"; return 0; }
  EKS_CH=17 bash "$ROOT/scripts/aws/eks-stack.sh" down || step "in-cluster teardown did not finish; going on, leftover volumes are deleted below"
}
destroy() {
  chdir_ch "$CH"; need_tf
  if [ "$CH" = 18 ]; then tw_env; else need_aws; fi
  if [ "$CH" = 17 ]; then
    [ "$(count_state 19)" = 0 ] || die "chapter 19 (flow logs) still has resources: scripts/tf/tf.sh destroy 19 first"
    # The monitor of chapter 18 lives in TrueWatch and costs nothing; the cluster costs money. A lost API key must not
    # keep the cluster alive, so this is a warning, not a stop.
    [ "$(count_state 18)" = 0 ] || echo "WARN chapter 18 (TrueWatch monitor) is still in its state; the cluster is destroyed anyway. Later: scripts/tf/tf.sh destroy 18 with a working API key, or delete the monitor \"[tw-mile-$TRAINEE-c18] Beacon finding arrived\" in the console"
    in_cluster_down
  fi
  tf destroy "${ASK[@]}"
  step "destroy c$CH finished"
  if [ "$CH" = 17 ]; then
    # volumes the CSI driver made (StorageClass tags) and could not delete before the cluster went; not in the state
    local vols v
    vols=$(aws --region "$AWS_REGION" ec2 describe-volumes --filters "Name=tag:Owner,Values=$TRAINEE" \
             "Name=tag:Purpose,Values=$PURPOSE" "Name=tag:tw-poc,Values=$TW_POC" Name=status,Values=available \
             --output text --query 'Volumes[].VolumeId')
    while read -r v; do
      [ -n "$v" ] && [ "$v" != None ] || continue
      aws --region "$AWS_REGION" ec2 delete-volume --volume-id "$v" >/dev/null; step "leftover EBS volume $v deleted"
    done < <(tr '\t' '\n' <<<"$vols")
  fi
  [ "$CH" != 17 ] || rm -rf "$ROOT/.tools/run/$TRAINEE"   # FlowPorts login and source tokens of the cluster that is gone
  case "$CH" in 16|17) rm -f "$KCFG" "$AWS_RUN/registry"; rmdir "$AWS_RUN" 2>/dev/null || true ;; esac
  [ "$(count_state "$CH")" = 0 ] || die "state c$CH still lists resources after destroy"
  step "state c$CH is empty; now: TRAINEE=$TRAINEE TW_POC=$TW_POC scripts/aws/verify-empty.sh"
}
state() { chdir_ch "$CH"; need_tf; tf state list; }

join() {  # chapter 19: the chapter-14 join, on the chapter-19 log group and the chapter-17 cluster
  local m="$CH" since ok=0 lg="tw-mile-$TRAINEE-c19-flowlogs" i
  case "$m" in [0-9a-f][0-9a-f]) ;; *) die "marker must be two hex characters" ;; esac
  need_aws
  # AWS begins to record about a minute after a flow log is made, and a request before that is never found (real run
  # 2026-12-31: probe 55 s too early, then 12 minutes of waiting for nothing). So wait for the first record, up to 5 min.
  local n=0; for i in $(seq "${FLOW_WAIT_TRIES:-20}"); do
    n=$(aws --region "$AWS_REGION" logs describe-log-streams --log-group-name "$lg" --output text --query 'length(logStreams)' 2>/dev/null || echo 0)
    [ "${n:-0}" -gt 0 ] && break; step "AWS has not recorded anything yet (try $i), waiting 15 s"; sleep "${FLOW_WAIT_SLEEP:-15}"
  done
  [ "${n:-0}" -gt 0 ] || die "no flow record in $lg yet: run join again in a few minutes"
  since=$(( $(date +%s) * 1000 - 60000 ))
  MM_TARGET=eks EKS_CH=17 bash "$ROOT/scripts/mm/probe.sh" "$m" || die "probe $m did not join 3/3 in Kafka"
  local dump="$ROOT/.tools/run/$TRAINEE/kafka-dump.txt" ev="$AWS_RUN/flowlog-$m.json"
  for i in $(seq 24); do   # up to 12 min: flow log delivery is best effort, usually minutes
    aws --region "$AWS_REGION" logs filter-log-events --log-group-name "$lg" --start-time "$since" --output json > "$ev"
    if python3 -I "$ROOT/scripts/aws/flowlog-join.py" "$dump" "$ev" --trace-prefix "5eed$m"; then ok=1; break; fi
    step "not all probe requests are in the flow logs yet (try $i of 24), waiting 30 s"; sleep 30
  done
  [ "$ok" = 1 ] && echo "RESULT PASS flowlog join $m" || { echo "RESULT FAIL flowlog join $m (after 12 min)"; exit 1; }
}

case "$CMD" in
  init|plan|apply|destroy|state|join) "$CMD" ;;
  *) echo "usage: $0 init|plan|apply|destroy|state <16|17|18|19> | join <marker>"; exit 2 ;;
esac
