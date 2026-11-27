#!/bin/zsh
# Captures README screenshots from the real app running the built-in demo library.
# Needs Screen Recording permission for the terminal app that runs it (System Settings › Privacy & Security).
set -euo pipefail
cd "$(dirname "$0")/.."

xcodebuild -project ArmoryAtHome.xcodeproj -scheme ArmoryAtHome -configuration Release \
  -destination 'platform=macOS,arch=arm64' -derivedDataPath build build -quiet
APP="build/Build/Products/Release/Armory At Home.app"
OUT=docs/screenshots
mkdir -p "$OUT"

for mode in light dark; do
  for route in overview firearm ammo purchases purchaseSheet rangeTripSheet; do
    pkill -f "Armory At Home.app/Contents/MacOS" 2>/dev/null || true
    sleep 1
    open -n "$APP" --args -demo -screenshotRoute "$route" -appearance "$mode"
    sleep 4
    ID=$(swift scripts/window-id.swift "Armory At Home")
    if ! screencapture -o -x -l "$ID" "$OUT/$route-$mode.png"; then
      echo "Capture failed. Give your terminal Screen Recording permission and run again." >&2
      exit 1
    fi
    echo "Saved $OUT/$route-$mode.png"
  done
done
pkill -f "Armory At Home.app/Contents/MacOS" 2>/dev/null || true
