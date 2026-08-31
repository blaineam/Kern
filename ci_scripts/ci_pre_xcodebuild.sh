#!/bin/zsh
set -euo pipefail
cd "$CI_PRIMARY_REPOSITORY_PATH"
./scripts/coverage-check.sh
