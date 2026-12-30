#!/usr/bin/env bash
# Download kubectl into .tools/bin (git-ignored) from dl.k8s.io and refuse it unless its SHA-256 equals the value
# pinned here. Version matches the k3s that k8s/colima-mm-local.sh starts (v1.35.0+k3s1). No brew, nothing global.
set -euo pipefail
cd "$(dirname "$0")/../.."
source scripts/arch.sh; need_arm64 "scripts/mm/fetch-kubectl.sh (chapters 6-20)"
VER=v1.35.0
case "$(uname -s)-$(uname -m)" in
  Darwin-arm64)  OS=darwin ARCH=arm64 WANT=cf699c56340dc775230fde4ef84237d27563ea6ef52164c7d078072b586c3918 ;;
  Linux-aarch64) OS=linux  ARCH=arm64 WANT=58f82f9fe796c375c5c4b8439850b0f3f4d401a52434052f2df46035a8789e25 ;;
  *) echo "FAIL no pinned kubectl hash for $(uname -s)-$(uname -m) (gap: only arm64 is pinned)"; exit 1 ;;
esac
if command -v sha256sum >/dev/null; then SHA="sha256sum"; else SHA="shasum -a 256"; fi
DEST=.tools/bin/kubectl
if [ -x "$DEST" ] && [ "$($SHA "$DEST" | cut -d' ' -f1)" = "$WANT" ]; then echo "PASS kubectl $VER (cached) $DEST"; exit 0; fi
mkdir -p .tools/bin
curl -fsSL --proto '=https' --tlsv1.2 -o "$DEST.part" "https://dl.k8s.io/release/$VER/bin/$OS/$ARCH/kubectl"
GOT=$($SHA "$DEST.part" | cut -d' ' -f1)
[ "$GOT" = "$WANT" ] || { rm -f "$DEST.part"; echo "FAIL kubectl SHA-256 mismatch: got $GOT want $WANT"; exit 1; }
chmod 0755 "$DEST.part"; mv "$DEST.part" "$DEST"
echo "PASS kubectl $VER $DEST"
