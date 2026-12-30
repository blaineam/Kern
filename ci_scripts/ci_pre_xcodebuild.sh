#!/bin/zsh
set -euo pipefail
cd "$CI_PRIMARY_REPOSITORY_PATH"
# Builds below WorldAccess.firstFreeBuild read as paid-up-front buyers, so a
# free build must never be numbered lower (the run counter has restarted before).
if [ -n "${CI_BUILD_NUMBER:-}" ] && [ "$CI_BUILD_NUMBER" -lt 51 ]; then
  echo "Build $CI_BUILD_NUMBER is below the free-app cutoff (51): set the Xcode Cloud next build number to 51 or higher."
  exit 1
fi
./scripts/coverage-check.sh
