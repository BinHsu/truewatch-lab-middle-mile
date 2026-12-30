#!/usr/bin/env bash
# Start (or reuse) the colima profile mm-local with k3s. Touches no other colima profile.
# colima adds a context colima-mm-local to ~/.kube/config and makes it current; this script puts the previous
# current-context back afterwards, so other projects' kubectl keeps pointing where it did.
set -euo pipefail
source "$(dirname "$0")/lib.sh"
source "$ROOT/scripts/arch.sh"; need_arm64 "the local cluster of chapters 6-10"
"$ROOT/scripts/mm/fetch-kubectl.sh"
prev=$(kubectl config current-context 2>/dev/null || true)
if colima status -p "$PROFILE" >/dev/null 2>&1; then
  pass "colima profile $PROFILE already running"
else
  colima start -p "$PROFILE" --runtime docker --kubernetes --kubernetes-version v1.35.0+k3s1 \
    --k3s-arg=--disable=traefik --k3s-arg=--disable=servicelb --cpu 4 --memory 8 --disk 40 --vm-type vz --mount-type virtiofs
fi
# Networks that intercept TLS: the VM has its own trust store. MM_EXTRA_CA_PEM=<file> adds that CA to this VM only
# (not to the host, not to other profiles) and restarts its docker daemon, which also pulls k3s's images.
if [ -n "${MM_EXTRA_CA_PEM:-}" ]; then
  colima ssh -p "$PROFILE" -- sudo tee /usr/local/share/ca-certificates/mm-extra-ca.crt < "$MM_EXTRA_CA_PEM" >/dev/null
  colima ssh -p "$PROFILE" -- sudo update-ca-certificates >/dev/null && colima ssh -p "$PROFILE" -- sudo systemctl restart docker
  pass "extra CA from MM_EXTRA_CA_PEM trusted inside $PROFILE"
fi
if [ -n "$prev" ] && [ "$prev" != "$CTX" ]; then kubectl config use-context "$prev" >/dev/null; echo "kubeconfig current-context restored to $prev"; fi
for _ in $(seq 60); do k get --raw /readyz >/dev/null 2>&1 && break; sleep 2; done
k get --raw /readyz >/dev/null && pass "cluster $CTX ready ($(k version -o json | python3 -c 'import json,sys;print(json.load(sys.stdin)["serverVersion"]["gitVersion"])'))"
