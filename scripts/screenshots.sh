#!/bin/zsh
# Captures README screenshots from the demo build, which has its own sample library. Your own copy of the app can stay open.
# Needs Screen Recording permission for the terminal app that runs it (System Settings › Privacy & Security).
set -euo pipefail
cd "$(dirname "$0")/.."

xcodebuild -project ArmoryAtHome.xcodeproj -scheme ArmoryAtHome -configuration "Debug Demo" \
  -destination 'platform=macOS,arch=arm64' -derivedDataPath build build -quiet
APP="build/Build/Products/Debug Demo/Armory At Home.app"
PROCESS="Products/Debug Demo/Armory At Home.app/Contents/MacOS"
OUT=${OUT:-docs/screenshots}
mkdir -p "$OUT"

for mode in light dark; do
  for route in overview firearm ammo gear purchases purchaseSheet rangeTripSheet; do
    pkill -f "$PROCESS" 2>/dev/null || true
    sleep 1
    open -n "$APP" --args -demo -screenshotRoute "$route" -appearance "$mode"
    sleep 3
    open "$APP"   # a reopen makes macOS show the window even when the launch happened in the background
    sleep 2
    ok=0
    for attempt in 1 2 3; do
      ID=$(swift scripts/window-id.swift "$(pgrep -f "$PROCESS" | head -1)" 2>/dev/null || true)
      if [[ -n "$ID" ]] && screencapture -o -x -l "$ID" "$OUT/$route-$mode.png" 2>/dev/null; then ok=1; break; fi
      open "$APP"; sleep 2
    done
    if [[ $ok -ne 1 ]]; then
      echo "Capture failed. Give your terminal Screen Recording permission and run again." >&2
      exit 1
    fi
    echo "Saved $OUT/$route-$mode.png"
  done
done
pkill -f "$PROCESS" 2>/dev/null || true
