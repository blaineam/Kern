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
        "/tmp/kern-shots-dd-$OUTPUT_KEY"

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

    # The full store scene set, replayable per locale: extra launch args
    # (e.g. -AppleLanguages) ride along via CAP_EXTRA_LAUNCH_ARGS-style
    # expansion in the $EXTRA array; $1 is the output directory.
    capture_scenes() {
        local out="$1"
        mkdir -p "$out"
        # shellcheck disable=SC2086
        kern_launch $EXTRA -KernLaunchRoute home   -KernWorld ocean
        cap_screenshot "$UDID" "$out/01-home-ocean.png"
        # shellcheck disable=SC2086
        kern_launch $EXTRA -KernLaunchRoute wheel  -KernWorld sunset  -KernDemoSolve 3
        cap_screenshot "$UDID" "$out/02-wheel-sunset.png"
        # shellcheck disable=SC2086
        kern_launch $EXTRA -KernLaunchRoute search -KernWorld forest  -KernDemoSolve 3
        cap_screenshot "$UDID" "$out/03-search-forest.png"
        # shellcheck disable=SC2086
        kern_launch $EXTRA -KernLaunchRoute chain  -KernWorld library -KernDemoSolve 6
        cap_screenshot "$UDID" "$out/04-chain-library.png"
        # shellcheck disable=SC2086
        kern_launch $EXTRA -KernLaunchRoute chain  -KernWorld printshop -KernDemoSolve 999
        cap_screenshot "$UDID" "$out/05-complete-printshop.png"
        # shellcheck disable=SC2086
        kern_launch $EXTRA -KernLaunchRoute home   -KernWorld midnight
        cap_screenshot "$UDID" "$out/06-home-midnight.png"
    }

    EXTRA=""
    capture_scenes "$DEVICE_OUT"

    # Localized store sets (CAP_LOCALES=big8 or a space list): the FULL scene
    # list per listing locale into <rawKey>/<locale>/, on every device leg —
    # these become each locale's App Store screenshots after framing.
    if [ -n "$(cap_locales)" ]; then
        for LOCALE in $(cap_locales); do
            echo "  — locale $LOCALE"
            EXTRA="$(cap_locale_args "$LOCALE")"
            capture_scenes "$DEVICE_OUT/$LOCALE"
        done
        EXTRA=""
    fi

    cap_teardown "$UDID" "$BUNDLE_ID"
done

echo ""
echo "==> Raw captures in $OUT_DIR/{iphone-6.9,ipad-13}"
echo "    Frame + upload with: ../_shared/update-screenshots.sh"
