#!/bin/sh
# Design exploration previews (branch design/explore): baseline plus directions A, B, C of Send and Chat,
# and one extra screen each, on a throwaway simulator. Same demo content and dead local relay as
# scripts/store-screenshots.sh, so nothing leaves the Mac.
# Usage: sh scripts/design-shots.sh [out-dir]   (default: ./design-shots)
set -eu
cd "$(dirname "$0")/.."
BUNDLE=com.harrisonfischberg.dlchat
OUT=${1:-design-shots}
WORK=$(mktemp -d)
UDID=$(xcrun simctl create "DLChat design" "iPhone 17 Pro")
cleanup() { xcrun simctl shutdown "$UDID" >/dev/null 2>&1 || true; xcrun simctl delete "$UDID" >/dev/null 2>&1 || true; rm -rf "$WORK"; }
trap cleanup EXIT INT TERM

xcodebuild -project DLChat.xcodeproj -scheme DLChat -configuration Debug \
  -destination "platform=iOS Simulator,id=$UDID" -derivedDataPath "$WORK/dd" build -quiet
xcrun simctl boot "$UDID"
xcrun simctl bootstatus "$UDID" >/dev/null
xcrun simctl install "$UDID" "$WORK/dd/Build/Products/Debug-iphonesimulator/DLChat.app"
xcrun simctl status_bar "$UDID" override --time "9:41" --batteryState charged --batteryLevel 100 --cellularBars 4 --wifiBars 3
mkdir -p "$OUT"

shot() { # design screen file
  xcrun simctl terminate "$UDID" "$BUNDLE" >/dev/null 2>&1 || true
  xcrun simctl launch "$UDID" "$BUNDLE" -seed-demo -reset-demo -store-shots -no-tor \
    -online-relays ws://127.0.0.1:1 -design "$1" -screen "$2" >/dev/null
  sleep 6
  xcrun simctl io "$UDID" screenshot "$OUT/$3.png" >/dev/null 2>&1
}
shot base compose baseline-1; shot base chat baseline-2
for d in A B C; do shot $d compose $d-1; shot $d chat $d-2; done
shot A readout A-3; shot B readout B-3; shot C decode C-3
