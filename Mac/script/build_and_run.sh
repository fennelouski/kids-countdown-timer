#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
ROOT="$PWD"
DD="$ROOT/.build/macos"
APP="$DD/Build/Products/Debug/Kids Countdown Timer.app"
BIN="$APP/Contents/MacOS/Kids Countdown Timer"
find_instance() {
  ps -axo pid=,command= | awk -v path="$BIN" '{pid=$1; sub(/^[[:space:]]*[0-9]+[[:space:]]+/,""); if ($0==path) print pid}'
}
while read -r pid; do if [[ -n "$pid" ]]; then kill "$pid" 2>/dev/null || true; fi; done < <(find_instance)
xcodebuild -project KidsCountdownMac.xcodeproj -scheme KidsCountdownMac \
  -destination 'platform=macOS' -derivedDataPath "$DD" -jobs 3 build CODE_SIGNING_ALLOWED=NO
case "${1:-}" in
  --build-only) ;;
  --verify)
    /usr/bin/open -g -n "$APP"
    for _ in {1..20}; do
      if [[ -n "$(find_instance)" ]]; then printf 'Running: %s\n' "$APP"; exit 0; fi
      sleep 1
    done
    echo "App did not launch." >&2; exit 1
    ;;
  "") /usr/bin/open -n "$APP";;
  *) echo "Usage: $0 [--build-only|--verify]" >&2; exit 2 ;;
esac
