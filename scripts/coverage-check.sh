#!/bin/zsh
# Coverage ratchet over the KernCore engine (pure SPM — no simulator needed).
# Raise MIN_COVERAGE as coverage grows; never lower it.
set -euo pipefail
cd "$(dirname "$0")/../KernCore"
MIN_COVERAGE=97.5

SCRATCH="${TMPDIR:-/tmp}/kerncore-coverage-build"
swift test --enable-code-coverage --scratch-path "$SCRATCH" >/dev/null

PROF="$(find "$SCRATCH" -name 'default.profdata' | head -1)"
BUNDLE="$(find "$SCRATCH" -name '*.xctest' \( -type d -o -type l \) | head -1)"
if [ -z "$PROF" ] || [ -z "$BUNDLE" ]; then
  echo "coverage: artifacts not found — failing loud rather than green"
  exit 1
fi
NAME="$(basename "$BUNDLE" .xctest)"
TOTAL=$(xcrun llvm-cov report "$BUNDLE/Contents/MacOS/$NAME" \
  -instr-profile "$PROF" -ignore-filename-regex '(Tests|\.build|DerivedSources)/' 2>/dev/null \
  | awk 'END { gsub(/%/, "", $10); print $10 }')
echo "KernCore line coverage: ${TOTAL}% (minimum ${MIN_COVERAGE}%)"
awk -v t="$TOTAL" -v m="$MIN_COVERAGE" 'BEGIN { exit (t+0 >= m+0) ? 0 : 1 }' || {
  echo "coverage below the ratchet"; exit 1; }
