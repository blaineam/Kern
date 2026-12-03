#!/usr/bin/env bash
#
# The same store captures as capture_screenshots.sh (same devices, six scenes, locales and output
# layout), driven by Hank: `hank shots` boots the simulators, applies the status bar, language and
# seeded defaults, relaunches the app per scene, waits for a settled frame, rejects any frame with a
# status-bar leak, and writes screenshots/<device>[/<locale>]/NN-scene.png.
#
# Usage: ./Tools/capture_screenshots_hank.sh        (CAP_DEVICES, CAP_LOCALES, CAP_SKIP_BASE as before;
#                                                    KERN_SHOTS_OUT=<dir> to write somewhere else)
set -euo pipefail

PROJECT_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$PROJECT_ROOT"
# shellcheck disable=SC1091
source "$PROJECT_ROOT/../_shared/screenshots/capture-lib.sh"
HANK="${HANK_BIN:-$PROJECT_ROOT/../_shared/hank/target/release/hank}"
[ -x "$HANK" ] || { echo "hank not built: cargo build --release in _shared/hank (or set HANK_BIN)" >&2; exit 2; }

BUNDLE_ID="com.blainemiller.Kern"
SCHEME="Kern"
PROJECT="Kern.xcodeproj"
OUT_DIR="${KERN_SHOTS_OUT:-$PROJECT_ROOT/screenshots}"
DEVICES=(
    "Kern Shots iPhone 17 Pro Max:iphone-6.9:iPhone 17 Pro Max:${KERN_SIM_IPHONE:-}"
    "Kern Shots iPad Pro 13:ipad-13:iPad Pro 13-inch (M4):${KERN_SIM_IPAD:-}"
)

echo "==> Generating Xcode project"
xcodegen generate > /dev/null

SPECS=(); UDIDS=()
for entry in "${DEVICES[@]}"; do
    IFS=: read -r DEVICE_NAME KEY DEVICE_TYPE PINNED <<<"$entry"
    if [ -n "${CAP_DEVICES:-}" ] && [[ " $CAP_DEVICES " != *" $KEY "* ]]; then continue; fi
    if [ -n "$PINNED" ]; then
        UDID="$PINNED"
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
    # Build and install once per device (Hank then only drives it).
    cap_boot "$UDID"
    xcrun simctl bootstatus "$UDID" -b >/dev/null
    echo "==> Building for $DEVICE_NAME"
    cap_build_install "$UDID" "$PROJECT" "$SCHEME" "$BUNDLE_ID" "$HOME/Library/Developer/Xcode/DerivedData/kern-shots-$KEY"
    if [ "${CAP_SKIP_BASE:-0}" != "1" ]; then rm -rf "$OUT_DIR/$KEY"; fi
    SPECS+=("$KEY:$UDID"); UDIDS+=("$UDID")
done
[ ${#SPECS[@]} -gt 0 ] || { echo "no device selected (CAP_DEVICES)" >&2; exit 2; }

# A failed run must not leave simulators running.
cleanup() { local rc=$?; for u in "${UDIDS[@]}"; do xcrun simctl shutdown "$u" >/dev/null 2>&1 || true; done; exit "$rc"; }
trap cleanup EXIT

SCENES="$(mktemp "${TMPDIR:-/tmp}/kern-scenes.XXXXXX")"
ARGS=("$SCENES" "${SPECS[@]}")
[ -n "$(cap_locales)" ] && ARGS+=(--locales "$(cap_locales)")
[ "${CAP_SKIP_BASE:-0}" = "1" ] && ARGS+=(--skip-base)
python3 "$PROJECT_ROOT/Tools/kern_scenes.py" "${ARGS[@]}"

echo "==> hank shots"
"$HANK" shots "$SCENES" --out "$OUT_DIR"
rm -f "$SCENES"
echo ""
echo "==> Raw captures in $OUT_DIR/{iphone-6.9,ipad-13}  (manifest.json lists every frame)"
echo "    Frame + upload with: ../_shared/update-screenshots.sh"
