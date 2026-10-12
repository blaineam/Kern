#!/usr/bin/env bash
#
# Captures Kern on the iPhone Duo: the COVER panel (1398x2034) and the INNER panel
# (2007x2853, landscape when unfolded) — App Store slot APP_IPHONE_DUO.
#
# PRECONDITION: two booted iPhone Duo simulators, one folded (cover live) and one
# unfolded (inner live). A fresh boot always comes up folded and the fold cannot be
# scripted, so unfold one in Xcode's device hub once; this script never boots,
# reboots or shuts a Duo sim down (that would drop the posture). See
# _shared/screenshots/capture-lib.sh (cap_duo_*).
#
# Output: screenshots/iphone-duo-cover/ and screenshots/iphone-duo-inner/ (English).
# Usage: ./Tools/capture_duo.sh
set -euo pipefail

PROJECT_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$PROJECT_ROOT"
# shellcheck disable=SC1091
source "$PROJECT_ROOT/../_shared/screenshots/capture-lib.sh"

BUNDLE_ID="com.blainemiller.Kern"
export CAP_APP_NAME="Kern"
export CAP_STATUSBAR_STRIP=0.032   # wide panels: keep the OCR leak band shallow
OUT_DIR="$PROJECT_ROOT/screenshots"

xcodegen generate > /dev/null
cap_duo_prepare "Kern.xcodeproj" "Kern" "$BUNDLE_ID" "$HOME/Library/Developer/Xcode/DerivedData/kern-shots-duo"

for POSTURE in cover inner; do
    UDID="$(cap_duo_udid "$POSTURE")"
    OUT="$OUT_DIR/iphone-duo-$POSTURE"
    rm -rf "$OUT"; mkdir -p "$OUT"
    echo "==> Duo $POSTURE ($UDID)"
    cap_seed_bool "$UDID" "$BUNDLE_ID" kern.music.enabled false
    scene() {  # scene <file> <launch args…>
        local file="$1"; shift
        cap_terminate_foreign "$UDID" "$BUNDLE_ID"
        xcrun simctl terminate "$UDID" "$BUNDLE_ID" >/dev/null 2>&1 || true
        xcrun simctl launch "$UDID" "$BUNDLE_ID" "$@" >/dev/null
        sleep 6   # boards generate + scenery settles (the Mac is often loaded)
        cap_duo_shot "$POSTURE" "$OUT/$file.png" 2
    }
    scene 01-home-ocean       -KernLaunchRoute home   -KernWorld ocean
    scene 02-wheel-sunset     -KernLaunchRoute wheel  -KernWorld sunset  -KernDemoSolve 3
    scene 03-search-forest    -KernLaunchRoute search -KernWorld forest  -KernDemoSolve 3
    scene 04-chain-library    -KernLaunchRoute chain  -KernWorld library -KernDemoSolve 6
    scene 05-complete-printshop -KernLaunchRoute chain -KernWorld printshop -KernDemoSolve 999
    xcrun simctl terminate "$UDID" "$BUNDLE_ID" >/dev/null 2>&1 || true
done
echo "✓ Duo captures: $OUT_DIR/iphone-duo-{cover,inner}"
