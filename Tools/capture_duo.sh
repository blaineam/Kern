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
    scene() {  # scene <out-dir> <file> <launch args…>
        local dir="$1" file="$2"; shift 2
        cap_terminate_foreign "$UDID" "$BUNDLE_ID"
        xcrun simctl terminate "$UDID" "$BUNDLE_ID" >/dev/null 2>&1 || true
        xcrun simctl launch "$UDID" "$BUNDLE_ID" "$@" >/dev/null
        sleep 6   # boards generate + scenery settles (the Mac is often loaded)
        cap_duo_shot "$POSTURE" "$dir/$file.png" 2
    }
    # The five store scenes, replayable per language. $EXTRA carries -AppleLanguages/-AppleLocale:
    # launch arguments reach the app's own strings and never reboot the sim, which would drop the
    # unfolded posture (a system-language change needs a reboot).
    capture_scenes() {
        local dir="$1"; mkdir -p "$dir"
        # shellcheck disable=SC2086
        {
        scene "$dir" 01-home-ocean         $EXTRA -KernLaunchRoute home   -KernWorld ocean
        scene "$dir" 02-wheel-sunset       $EXTRA -KernLaunchRoute wheel  -KernWorld sunset  -KernDemoSolve 3
        scene "$dir" 03-search-forest      $EXTRA -KernLaunchRoute search -KernWorld forest  -KernDemoSolve 3
        scene "$dir" 04-chain-library      $EXTRA -KernLaunchRoute chain  -KernWorld library -KernDemoSolve 6
        scene "$dir" 05-complete-printshop $EXTRA -KernLaunchRoute chain  -KernWorld printshop -KernDemoSolve 999
        }
    }
    EXTRA=""
    capture_scenes "$OUT"
    # Localized sets (CAP_LOCALES=big8 or a space list) -> <rawKey>/<locale>/, every scene each.
    for LOCALE in $(cap_locales); do
        echo "  — locale $LOCALE"
        EXTRA="$(cap_locale_args "$LOCALE")"
        capture_scenes "$OUT/$LOCALE"
    done
    xcrun simctl terminate "$UDID" "$BUNDLE_ID" >/dev/null 2>&1 || true
done
echo "✓ Duo captures: $OUT_DIR/iphone-duo-{cover,inner}"
