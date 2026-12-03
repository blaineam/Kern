#!/usr/bin/env bash
#
# Captures App Store-ready PNGs of Kern from dedicated iPhone 17 Pro Max and
# iPad Pro 13-inch simulators across the showcase scenes. Every scene pins its world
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

# Each leg runs on a simulator that belongs to Kern alone: other apps' rigs
# share this Mac, and a shared simulator has captured the wrong app before.
# KERN_SIM_IPHONE / KERN_SIM_IPAD pin a UDID; otherwise a dedicated
# "Kern Shots …" device is found or created (never the stock-named one).
DEVICES=(
    "Kern Shots iPhone 17 Pro Max:iphone-6.9:iPhone 17 Pro Max:${KERN_SIM_IPHONE:-}"
    "Kern Shots iPad Pro 13:ipad-13:iPad Pro 13-inch (M4):${KERN_SIM_IPAD:-}"
)
# CAP_DEVICES=iphone-6.9 (or ipad-13) runs one leg only.

OUT_DIR="${KERN_SHOTS_OUT:-$PROJECT_ROOT/screenshots}"

echo "==> Generating Xcode project"
xcodegen generate > /dev/null

# Simulator-wide language: -AppleLanguages only reaches the app's own
# strings; system chrome (the definition sheet, alerts) follows the device.
# A language change needs a reboot to land, and a reboot can drop the
# appearance and status-bar overrides, so all three are reapplied together.
kern_set_system_language() {
    local udid="$1" lang="$2" locale="$3"
    xcrun simctl spawn "$udid" defaults write -g AppleLanguages -array "$lang"
    xcrun simctl spawn "$udid" defaults write -g AppleLocale -string "$locale"
    xcrun simctl shutdown "$udid" >/dev/null 2>&1 || true
    xcrun simctl boot "$udid"
    xcrun simctl bootstatus "$udid" >/dev/null
    xcrun simctl ui "$udid" appearance light
    cap_clean_statusbar "$udid" "$BUNDLE_ID"
}

# Keep a frame only once two captures agree (see Tools/frames_settled.py):
# a mid-transition board or a card still sliding in never ships.
kern_shot() {
    local udid="$1" out="$2" tries=0
    local a="${TMPDIR:-/tmp}/.kern-a-$$.png" b="${TMPDIR:-/tmp}/.kern-b-$$.png"
    sleep 2
    xcrun simctl io "$udid" screenshot "$a" >/dev/null
    while :; do
        sleep 1.5
        xcrun simctl io "$udid" screenshot "$b" >/dev/null
        if python3 "$PROJECT_ROOT/Tools/frames_settled.py" "$a" "$b" >/dev/null; then
            break
        fi
        mv -f "$b" "$a"
        tries=$((tries + 1))
        if [ "$tries" -ge 12 ]; then
            echo "  ✗ $(basename "$out") never settled" >&2
            return 1
        fi
    done
    rm -f "$a" "$b"
    cap_screenshot "$udid" "$out" 0
}

# A failed leg must not leave its simulator running. The trap keeps the
# script's own exit status (an EXIT trap that ends in a successful command
# would otherwise report a failed capture as success).
kern_cleanup() {
    local rc=$?
    if [ -n "${UDID:-}" ]; then
        xcrun simctl shutdown "$UDID" >/dev/null 2>&1 || true
    fi
    exit "$rc"
}
trap kern_cleanup EXIT

for entry in "${DEVICES[@]}"; do
    IFS=: read -r DEVICE_NAME OUTPUT_KEY DEVICE_TYPE PINNED_UDID <<<"$entry"
    if [ -n "${CAP_DEVICES:-}" ] && [[ " $CAP_DEVICES " != *" $OUTPUT_KEY "* ]]; then
        continue
    fi
    DEVICE_OUT="$OUT_DIR/$OUTPUT_KEY"
    # CAP_SKIP_BASE=1 re-captures only the listed CAP_LOCALES and leaves the
    # English base set and every other locale's set on disk untouched.
    if [ "${CAP_SKIP_BASE:-0}" != "1" ]; then
        rm -rf "$DEVICE_OUT"
    fi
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
    if [ -n "$PINNED_UDID" ]; then
        UDID="$PINNED_UDID"
    else
        UDID="$(xcrun simctl list devices -j | python3 -c "
import json, sys
for devs in json.load(sys.stdin)['devices'].values():
    for d in devs:
        if d['name'] == '$DEVICE_NAME' and d.get('isAvailable', True):
            print(d['udid']); sys.exit(0)
")"
        if [ -z "$UDID" ]; then
            DTYPE="$(xcrun simctl list devicetypes -j | python3 -c "
import json, sys
for dt in json.load(sys.stdin)['devicetypes']:
    if dt['name'] == '$DEVICE_TYPE':
        print(dt['identifier']); sys.exit(0)
sys.exit('device type not found: $DEVICE_TYPE')
")"
            UDID="$(xcrun simctl create "$DEVICE_NAME" "$DTYPE" "$(cap_pick_runtime)")"
        fi
    fi
    cap_boot "$UDID"
    xcrun simctl bootstatus "$UDID" -b >/dev/null
    xcrun simctl ui "$UDID" appearance light
    cap_clean_statusbar "$UDID"

    echo "  Building…"
    cap_build_install "$UDID" "$PROJECT" "$SCHEME" "$BUNDLE_ID" \
        "$HOME/Library/Developer/Xcode/DerivedData/kern-shots-$OUTPUT_KEY"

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
        kern_shot "$UDID" "$out/01-home-ocean.png"
        # shellcheck disable=SC2086
        kern_launch $EXTRA -KernLaunchRoute wheel  -KernWorld sunset  -KernDemoSolve 3
        kern_shot "$UDID" "$out/02-wheel-sunset.png"
        # shellcheck disable=SC2086
        kern_launch $EXTRA -KernLaunchRoute search -KernWorld forest  -KernDemoSolve 3
        kern_shot "$UDID" "$out/03-search-forest.png"
        # shellcheck disable=SC2086
        kern_launch $EXTRA -KernLaunchRoute chain  -KernWorld library -KernDemoSolve 6
        kern_shot "$UDID" "$out/04-chain-library.png"
        # shellcheck disable=SC2086
        kern_launch $EXTRA -KernLaunchRoute chain  -KernWorld printshop -KernDemoSolve 999
        kern_shot "$UDID" "$out/05-complete-printshop.png"
        # shellcheck disable=SC2086
        kern_launch $EXTRA -KernLaunchRoute home   -KernWorld midnight
        kern_shot "$UDID" "$out/06-home-midnight.png"
    }

    EXTRA=""
    if [ "${CAP_SKIP_BASE:-0}" != "1" ]; then
        kern_set_system_language "$UDID" en en_US
        capture_scenes "$DEVICE_OUT"
    fi

    # Localized store sets (CAP_LOCALES=big8 or a space list): the FULL scene
    # list per listing locale into <rawKey>/<locale>/, on every device leg —
    # these become each locale's App Store screenshots after framing.
    if [ -n "$(cap_locales)" ]; then
        for LOCALE in $(cap_locales); do
            echo "  — locale $LOCALE"
            EXTRA="$(cap_locale_args "$LOCALE")"
            SYS_LANG="$(printf '%s' "$EXTRA" | sed -E 's/.*-AppleLanguages \(([^)]*)\).*/\1/')"
            SYS_LOCALE="${EXTRA##* }"
            kern_set_system_language "$UDID" "$SYS_LANG" "$SYS_LOCALE"
            capture_scenes "$DEVICE_OUT/$LOCALE"
        done
        EXTRA=""
    fi

    cap_teardown "$UDID" "$BUNDLE_ID"
    # Hand the Mac back: a finished leg leaves nothing running.
    xcrun simctl shutdown "$UDID" >/dev/null 2>&1 || true
done

echo ""
echo "==> Raw captures in $OUT_DIR/{iphone-6.9,ipad-13}"
echo "    Frame + upload with: ../_shared/update-screenshots.sh"
