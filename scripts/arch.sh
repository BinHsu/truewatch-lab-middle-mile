# Sourced by the scripts that start chapters 6-10, 12-15 and 17-20: the third-party binaries and images of these chapters
# are pinned for arm64. Say so in one line before anything is downloaded, started or paid for. Never call it from a script
# that cleans up or checks for leftovers: those must work everywhere.
need_arm64() {  # what was about to start
  local m; m=$(uname -m)
  case "$m" in arm64|aarch64) return 0 ;; esac
  if [ "$(sysctl -n hw.optional.arm64 2>/dev/null)" = 1 ]; then   # an Intel (Rosetta) shell on an Apple silicon Mac
    echo "FAIL $1: this terminal runs in Intel mode (Rosetta) on an arm64 Mac. Open a native terminal and run the command again. Nothing was started."
  else
    echo "FAIL $1 runs on arm64 computers only, this one is $m (docs/gap-list.md row 6). Chapters 1-5 work here. Nothing was started."
  fi
  exit 1
}
