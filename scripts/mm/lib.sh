# Shared settings for scripts/mm/*.sh (sourced, not run). One trainee = one namespace mm-<trainee> on the colima
# profile mm-local. Every object carries labels Owner=<trainee> and Purpose=truewatch-lab-middle-mile.
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
TRAINEE="${TRAINEE:-t01}"
case "$TRAINEE" in *[!a-z0-9]*|"") echo "FAIL TRAINEE must be lowercase letters/digits, got '$TRAINEE'"; exit 2 ;; esac
NS="mm-$TRAINEE"
PREFIX="mm-$TRAINEE-"
PURPOSE="truewatch-lab-middle-mile"
PROFILE="${MM_PROFILE:-mm-local}"
CTX="colima-$PROFILE"
STATE="$ROOT/.tools/run/$TRAINEE"           # admin password, API key, source tokens (mode 0700)
export PATH="$ROOT/.tools/bin:$PATH"
export DOCKER_HOST="unix://$HOME/.colima/$PROFILE/docker.sock"   # only this profile's daemon, never 'default'
k() { kubectl --context "$CTX" "$@"; }
# Week 3 (chapters 12-15): MM_TARGET=eks runs the same scripts against the EKS cluster tw-mile-<trainee>-c12 through
# the kubeconfig that scripts/aws/eks-updown.sh wrote (.tools/run/aws-<trainee>/kubeconfig), with the overlay
# k8s/overlays/eks and images from the trainee's ECR (registry written by scripts/aws/eks-stack.sh images).
MM_TARGET="${MM_TARGET:-local}"
case "$MM_TARGET" in local|eks) ;; *) echo "FAIL MM_TARGET must be local or eks, got '$MM_TARGET'"; exit 2 ;; esac
if [ "$MM_TARGET" = eks ]; then
  AWS_RUN="$ROOT/.tools/run/aws-$TRAINEE"
  KCFG="$AWS_RUN/kubeconfig"
  REGISTRY="$(cat "$AWS_RUN/registry" 2>/dev/null || true)"   # <account>.dkr.ecr.<region>.amazonaws.com, never committed
  # week 4 (scripts/tf/tf.sh): EKS_CH=17 targets the Terraform-built cluster tw-mile-<trainee>-c17, its ECR
  # repositories and the tw-poc=mile-week4 tag; unset = week 3 (c12, mile-week3), unchanged
  EKS_CH="${EKS_CH:-12}"
  case "$EKS_CH" in 12) EKS_TW_POC=mile-week3 ;; 17) EKS_TW_POC=mile-week4 ;;
    *) echo "FAIL EKS_CH must be 12 (week 3) or 17 (week 4), got '$EKS_CH'"; exit 2 ;; esac
  CTX="eks tw-mile-$TRAINEE-c$EKS_CH"
  k() { kubectl --kubeconfig "$KCFG" "$@"; }
fi
FAILS=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; FAILS=$((FAILS + 1)); }

# inventory: everything of this trainee that must not exist on an empty cluster. Prints PASS/FAIL per kind.
inventory() {
  local n
  if k get namespace "$NS" >/dev/null 2>&1; then fail "namespace $NS exists"; else pass "no namespace $NS"; fi
  n=$(k get pvc -A -o jsonpath='{range .items[*]}{.metadata.namespace}/{.metadata.name} {.metadata.labels.Owner}{"\n"}{end}' \
      | awk -v ns="$NS" -v p="$PREFIX" -v o="$TRAINEE" '$1 ~ "^"ns"/" || $1 ~ "/"p || $2 == o' | sort -u)
  if [ -n "$n" ]; then fail "PVCs left: $(echo $n)"; else pass "no PVC of $TRAINEE (namespace $NS, name $PREFIX*, label Owner=$TRAINEE)"; fi
  n=$(k get pv -o jsonpath='{range .items[*]}{.metadata.name} {.spec.claimRef.namespace}/{.spec.claimRef.name}{"\n"}{end}' \
      | awk -v ns="$NS" -v p="$PREFIX" '$2 ~ "^"ns"/" || $2 ~ "/"p')
  if [ -n "$n" ]; then fail "PVs left: $(echo $n)"; else pass "no PV bound to $TRAINEE claims"; fi
  n=$(k get all,cm,secret,sa,role,rolebinding,job -A -l "Owner=$TRAINEE" -o name 2>/dev/null)
  if [ -n "$n" ]; then fail "objects labelled Owner=$TRAINEE: $(echo $n)"; else pass "no object labelled Owner=$TRAINEE in any namespace"; fi
  n=$(k get clusterrole,clusterrolebinding -l "Owner=$TRAINEE" -o name 2>/dev/null)
  if [ -n "$n" ]; then fail "cluster-scoped objects: $(echo $n)"; else pass "no cluster-scoped object labelled Owner=$TRAINEE"; fi
  n=$(docker images --format '{{.Repository}}:{{.Tag}}' | grep "^$PREFIX" || true)
  if [ -n "$n" ]; then fail "images left in profile $PROFILE: $(echo $n)"; else pass "no image $PREFIX* in profile $PROFILE"; fi
  # k3s runs pods on this profile's docker: containers of finished Jobs stay (exited) until removed
  n=$( (docker ps -a --filter "label=io.kubernetes.pod.namespace=$NS" --format '{{.Names}}'; \
        docker ps -a --format '{{.Names}} {{.Image}}' | grep -E "(^| )$PREFIX" | cut -d' ' -f1) | sort -u)
  if [ -n "$n" ]; then fail "containers left: $(echo $n)"; else pass "no container of $TRAINEE"; fi
  if [ -e "$STATE" ]; then fail "local state $STATE exists"; else pass "no local state .tools/run/$TRAINEE"; fi
}

need_cluster() {
  command -v kubectl >/dev/null || { echo "FAIL kubectl not in .tools/bin: run scripts/mm/fetch-kubectl.sh"; exit 1; }
  if [ "$MM_TARGET" = eks ]; then
    [ -f "$KCFG" ] || { echo "FAIL no kubeconfig $KCFG: run CHAPTER=12 scripts/aws/eks-updown.sh up (or nodes)"; exit 1; }
    k get --raw /readyz >/dev/null 2>&1 || { echo "FAIL cluster $CTX not reachable with $KCFG"; exit 1; }
    return 0
  fi
  k get --raw /readyz >/dev/null 2>&1 || { echo "FAIL cluster $CTX not reachable: run scripts/mm/cluster-up.sh"; exit 1; }
  docker info >/dev/null 2>&1 || { echo "FAIL docker daemon of profile $PROFILE not reachable at $DOCKER_HOST"; exit 1; }
}

result() {
  if [ "$FAILS" = 0 ]; then echo "RESULT PASS $1"; exit 0; else echo "RESULT FAIL $1 ($FAILS failing checks)"; exit 1; fi
}

# FlowPorts admin API through a port-forward that lives only as long as the calling script.
FP_PORT="${FP_PORT:-18081}"
pf_start() {
  mkdir -p "$STATE"; chmod 0700 "$STATE"
  if [ "$MM_TARGET" = eks ]; then exec_pf() { exec kubectl --kubeconfig "$KCFG" -n "$NS" port-forward svc/flowports "$FP_PORT:8080"; }
  else exec_pf() { exec kubectl --context "$CTX" -n "$NS" port-forward svc/flowports "$FP_PORT:8080"; }; fi
  exec_pf >"$STATE/port-forward.log" 2>&1 &
  PF_PID=$!
  trap pf_stop EXIT
  export FP_ADMIN="http://127.0.0.1:$FP_PORT"
  for _ in $(seq 30); do curl -fs -o /dev/null "$FP_ADMIN/api/v1/setup" && return 0; sleep 1; done
  echo "FAIL port-forward to svc/flowports did not answer"; return 1
}
pf_stop() { [ -n "${PF_PID:-}" ] && kill "$PF_PID" 2>/dev/null; PF_PID=; }

# render [dir]: an overlay (default the full-stack k8s/overlays/local, or k8s/chapters/chNN) with the trainee
# substituted (the overlays are written for t01).
render() {
  if [ "$MM_TARGET" = eks ]; then
    [ -n "$REGISTRY" ] || { echo "FAIL no registry in $AWS_RUN/registry: run scripts/aws/eks-stack.sh images" >&2; return 1; }
    kubectl kustomize "${1:-$ROOT/k8s/overlays/eks}" | sed -e "s/mm-t01/mm-$TRAINEE/g" -e "s/Owner: t01\$/Owner: $TRAINEE/" \
      -e "s/Owner=t01\$/Owner=$TRAINEE/" -e "s/tw-mile-t01-c12-/tw-mile-t01-c$EKS_CH-/g" -e "s/tw-poc=mile-week3\$/tw-poc=$EKS_TW_POC/" \
      -e "s/tw-mile-t01-/tw-mile-$TRAINEE-/g" -e "s#registry\.invalid/#$REGISTRY/#g"
    return
  fi
  kubectl kustomize "${1:-$ROOT/k8s/overlays/local}" | sed -e "s/mm-t01/mm-$TRAINEE/g" -e "s/Owner: t01\$/Owner: $TRAINEE/"
}
# job: fill a template from k8s/jobs/ (key=value pairs replace @KEY@) and apply it
job_apply() {
  local f=$1; shift; local s; s=$(sed "s/@TRAINEE@/$TRAINEE/g" "$ROOT/k8s/jobs/$f")
  local kv; for kv in "$@"; do s=$(printf '%s' "$s" | sed "s/@${kv%%=*}@/${kv#*=}/g"); done
  # on EKS: probe image from ECR, arm64 node, and never on the app's node (chapter 14 sees the request on the wire)
  [ "$MM_TARGET" = eks ] && s=$(printf '%s\n' "$s" | python3 -I "$ROOT/scripts/aws/eks-job.py" "$REGISTRY" "$TRAINEE" "$EKS_CH")
  # A Job's pod template cannot change and a finished Job is not re-run by apply: a second probe with the same marker
  # silently reused the first run's Job and logs (real run 2026-12-04, probe c2 at 19:39 read the 19:12 output).
  printf '%s\n' "$s" | k delete -f - --ignore-not-found --wait=true >/dev/null 2>&1
  printf '%s\n' "$s" | k apply -f - >/dev/null
}
kafka_end() {  # end offset of lab-events (one partition)
  k -n "$NS" exec kafka-0 -- /opt/kafka/bin/kafka-get-offsets.sh --bootstrap-server localhost:9092 --topic lab-events 2>/dev/null \
    | awk -F: '{s+=$3} END {print s+0}'
}
kafka_dump() {  # whole topic up to the current end offset to $1, same line format as scripts/kafka-dump.sh
  k -n "$NS" exec kafka-0 -- /opt/kafka/bin/kafka-console-consumer.sh --bootstrap-server localhost:9092 --topic lab-events \
    --from-beginning --max-messages "$(kafka_end)" --timeout-ms 15000 --formatter-property print.timestamp=true --formatter-property print.offset=true \
    >"$1" 2>/dev/null || true
}
