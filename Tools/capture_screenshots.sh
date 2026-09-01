#!/usr/bin/env bash
#
# Captures App Store-ready PNGs of Kern from iPhone 17 Pro Max and iPad Pro
# 13-inch simulators across the showcase scenes. Every scene pins its world
# (world-of-day varies) and stages honest mid-play state via -KernDemoSolve
# (real words submitted on the real daily board). Output goes to
# screenshots/<device>/ at native resolution; framing (Monkr) + ASC upload
# happen in the shared update-screenshots.sh pipeline.
#
# Usage: ./Tools/capture_screenshots.sh
set -euo pipefail

PROJECT_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$PROJECT_ROOT"
# shellcheck disable=SC1091
source "$PROJECT_ROOT/../_shared/screenshots/capture-lib.sh"

BUNDLE_ID="com.blainemiller.Kern"
SCHEME="Kern"
PROJECT="Kern.xcodeproj"
# iPadOS prints the foreground app's own name in the status bar; name it so
# the OCR leak guard only rejects OTHER apps' names.
export CAP_APP_NAME="Kern"

DEVICES=(
    "iPhone 17 Pro Max:iphone-6.9"
    "iPad Pro 13-inch (M4):ipad-13"
)

OUT_DIR="$PROJECT_ROOT/screenshots"

echo "==> Generating Xcode project"
xcodegen generate > /dev/null

for entry in "${DEVICES[@]}"; do
    DEVICE_NAME="${entry%%:*}"
    OUTPUT_KEY="${entry##*:}"
    DEVICE_OUT="$OUT_DIR/$OUTPUT_KEY"
    rm -rf "$DEVICE_OUT"
    mkdir -p "$DEVICE_OUT"

    echo ""
    echo "==> $DEVICE_NAME"
    # OCR leak-guard strip height: the iPad nav bar sits inside a 6% strip
    # (its own back chevron reads as a "leak"), so scan a shallower band.
    if [ "$OUTPUT_KEY" = "ipad-13" ]; then
        export CAP_STATUSBAR_STRIP=0.032
    else
        export CAP_STATUSBAR_STRIP=0.06
    fi
    UDID="$(cap_resolve_udid "$DEVICE_NAME")"
    cap_boot "$UDID"
    cap_clean_statusbar "$UDID"

    echo "  Building…"
    cap_build_install "$UDID" "$PROJECT" "$SCHEME" "$BUNDLE_ID" \
        "$PROJECT_ROOT/.build-screenshots-$OUTPUT_KEY"

    # Kern scenes need several launch arguments (route + world pin + staged
    # solves), so launch directly instead of cap_launch's single-route form.
    kern_launch() {
        # Per-scene hygiene: a foreign app surfacing between scenes plants a
        # "back to app" breadcrumb the OCR guard rejects.
        cap_terminate_foreign "$UDID" "$BUNDLE_ID"
        xcrun simctl terminate "$UDID" "$BUNDLE_ID" >/dev/null 2>&1 || true
        xcrun simctl launch "$UDID" "$BUNDLE_ID" "$@" >/dev/null
        sleep 5   # boards generate + scenery settles
    }
    shot() { cap_screenshot "$UDID" "$DEVICE_OUT/$1.png"; }

    # Music off for deterministic, silent captures.
    cap_seed_bool "$UDID" "$BUNDLE_ID" kern.music.enabled false

    kern_launch -KernLaunchRoute home   -KernWorld ocean
    shot "01-home-ocean"
    kern_launch -KernLaunchRoute wheel  -KernWorld sunset  -KernDemoSolve 3
    shot "02-wheel-sunset"
    kern_launch -KernLaunchRoute search -KernWorld forest  -KernDemoSolve 3
    shot "03-search-forest"
    kern_launch -KernLaunchRoute chain  -KernWorld library -KernDemoSolve 6
    shot "04-chain-library"
    kern_launch -KernLaunchRoute chain  -KernWorld printshop -KernDemoSolve 999
    shot "05-complete-printshop"
    kern_launch -KernLaunchRoute home   -KernWorld midnight
    shot "06-home-midnight"

    # Localized captures (CAP_LOCALES=big8 or a space list): the two hero
    # scenes the creative-assets banners embed, rendered in each listing
    # locale, into <rawKey>/<locale>/. iPhone only — the banner device frame
    # is a phone. The OCR status-bar guard still applies per frame.
    if [ "$OUTPUT_KEY" = "iphone-6.9" ] && [ -n "$(cap_locales)" ]; then
        for LOCALE in $(cap_locales); do
            echo "  — locale $LOCALE"
            mkdir -p "$DEVICE_OUT/$LOCALE"
            # shellcheck disable=SC2046
            kern_launch $(cap_locale_args "$LOCALE") -KernLaunchRoute home  -KernWorld ocean
            cap_screenshot "$UDID" "$DEVICE_OUT/$LOCALE/01-home-ocean.png"
            # shellcheck disable=SC2046
            kern_launch $(cap_locale_args "$LOCALE") -KernLaunchRoute wheel -KernWorld sunset -KernDemoSolve 3
            cap_screenshot "$UDID" "$DEVICE_OUT/$LOCALE/02-wheel-sunset.png"
        done
    fi

    cap_teardown "$UDID" "$BUNDLE_ID"
done

echo ""
echo "==> Raw captures in $OUT_DIR/{iphone-6.9,ipad-13}"
echo "    Frame + upload with: ../_shared/update-screenshots.sh"
