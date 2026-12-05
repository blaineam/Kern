#!/usr/bin/env bash
#
# The same Duo captures as capture_duo.sh (cover 1398x2034 and inner 2007x2853, five scenes, English plus CAP_LOCALES via launch
# arguments), driven by Hank (see _shared/screenshots/hank-capture.sh: hank_capture_duo). Same precondition: two booted iPhone Duo
# simulators, one folded and one unfolded; this never boots or shuts one down.
# Output: screenshots/iphone-duo-cover/ and iphone-duo-inner/ (+ <locale>/ with CAP_LOCALES). KERN_SHOTS_OUT=<dir> writes elsewhere.
set -euo pipefail
PROJECT_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$PROJECT_ROOT"
# shellcheck disable=SC1091
source "$PROJECT_ROOT/../_shared/screenshots/hank-capture.sh"
BUNDLE_ID="com.blainemiller.Kern"
SCHEME="Kern"; PROJECT="Kern.xcodeproj"
SCENES_FILE="Tools/kern-duo.shots.json"
OUT_DIR="${KERN_SHOTS_OUT:-$PROJECT_ROOT/screenshots}"
XCODEGEN=1
export CAP_APP_NAME="Kern"
export HANK_BASE=true; [ "${CAP_SKIP_BASE:-0}" = 1 ] && HANK_BASE=false
hank_capture_duo
