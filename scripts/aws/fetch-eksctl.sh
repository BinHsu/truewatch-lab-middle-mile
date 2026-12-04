#!/usr/bin/env bash
# Download eksctl into .tools/bin (git-ignored) from its GitHub release and refuse it unless the tarball's SHA-256
# equals the value pinned here (copied from that release's eksctl_checksums.txt on 2026-12-04). No brew, nothing global.
# v0.232.0 (2026-11-19) rather than v0.233.0 (2026-12-03): a release two weeks old instead of one day old.
set -euo pipefail
cd "$(dirname "$0")/../.."
VER=v0.232.0
case "$(uname -s)-$(uname -m)" in
  Darwin-arm64)  ASSET=eksctl_Darwin_arm64.tar.gz WANT=40f8b447f8b2cc8484d46a43930296d64282008c98c14a023c37a1cc44d74ee5 ;;
  Linux-aarch64) ASSET=eksctl_Linux_arm64.tar.gz  WANT=30172dea0a5d9575074b9e9582a087bc406bbeb53d68686829cdcecbb443d501 ;;
  *) echo "FAIL no pinned eksctl hash for $(uname -s)-$(uname -m) (gap: only arm64 is pinned)"; exit 1 ;;
esac
if command -v sha256sum >/dev/null; then SHA="sha256sum"; else SHA="shasum -a 256"; fi
DEST=.tools/bin/eksctl
if [ -x "$DEST" ] && "$DEST" version 2>/dev/null | grep -q "^${VER#v}$"; then echo "PASS eksctl $VER (cached) $DEST"; exit 0; fi
mkdir -p .tools/bin .tools/dl
curl -fsSL --proto '=https' --tlsv1.2 -o ".tools/dl/$ASSET" "https://github.com/eksctl-io/eksctl/releases/download/$VER/$ASSET"
GOT=$($SHA ".tools/dl/$ASSET" | cut -d' ' -f1)
[ "$GOT" = "$WANT" ] || { rm -f ".tools/dl/$ASSET"; echo "FAIL eksctl SHA-256 mismatch: got $GOT want $WANT"; exit 1; }
tar -xzf ".tools/dl/$ASSET" -C .tools/dl eksctl
chmod 0755 .tools/dl/eksctl; mv .tools/dl/eksctl "$DEST"
echo "PASS eksctl $VER $DEST"
