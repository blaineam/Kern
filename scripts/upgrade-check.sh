#!/usr/bin/env bash
# The new build must open over what the build before the paywall change left behind.
set -euo pipefail
base=d730e3bdd5bd068d2e0fabe69dd4adacfa1e3d7e
app="$(cd "$(dirname "$0")/.." && pwd)"
old="$app/../Kern-old"
git -C "$app" fetch -q --depth 1 origin "$base"
rm -rf "$old"; mkdir -p "$old"; git -C "$app" archive "$base" | tar -x -C "$old"
dd="$(mktemp -d)"
sim="$(xcrun simctl create "Upgrade $$" com.apple.CoreSimulator.SimDeviceType.iPhone-17-Pro)"
trap 'xcrun simctl shutdown "$sim" >/dev/null 2>&1 || true; xcrun simctl delete "$sim" || true; rm -rf "$dd" "$old"' EXIT
xcrun simctl bootstatus "$sim" -b >/dev/null
build() { (cd "$1" && xcodegen generate -q && xcodebuild build -quiet -project Kern.xcodeproj -scheme Kern -destination "platform=iOS Simulator,id=$sim" -derivedDataPath "$2" CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM=); }
build "$old" "$dd/old"
build "$app" "$dd/new"
id=com.blainemiller.Kern
xcrun simctl install "$sim" "$dd/old/Build/Products/Debug-iphonesimulator/Kern.app"
xcrun simctl launch "$sim" "$id"; sleep 15; xcrun simctl terminate "$sim" "$id"
xcrun simctl install "$sim" "$dd/new/Build/Products/Debug-iphonesimulator/Kern.app"
xcrun simctl launch "$sim" "$id"; sleep 20
xcrun simctl spawn "$sim" launchctl list | grep "$id" >/dev/null || { echo "the new build did not stay running over the old data"; exit 1; }
echo "opened over the old data"
