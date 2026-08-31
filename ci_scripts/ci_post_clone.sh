#!/bin/zsh
# Xcode Cloud post-clone: skip docs-only pushes, then generate the project.
# NOTE: exiting non-zero is the ONLY way to stop an Xcode Cloud run early. A
# run that ends with the banner below is a DELIBERATE SKIP, not a broken build.
set -euo pipefail
cd "$CI_PRIMARY_REPOSITORY_PATH"

if [ -n "${CI_COMMIT:-}" ] && git rev-parse "${CI_COMMIT}^2" >/dev/null 2>&1; then
  RANGE="${CI_COMMIT}^1..${CI_COMMIT}"
else
  RANGE="${CI_COMMIT}^..${CI_COMMIT}"
fi
__CHANGED="$(git diff --name-only $RANGE 2>/dev/null || true)"
if [ -n "$__CHANGED" ]; then
  __RELEVANT="$(printf '%s\n' "$__CHANGED" | grep -vE '(^|/)(docs|screenshots|appstore|AppStore|Documentation|\.claude)/|\.(md|monkr)$|(^|/)(\.gitignore|\.local-ci\.conf|\.local-screenshots\.conf|knox\.config\.mjs|soren\.config\.mjs|changelog\.txt|build\.log)$' || true)"
  if [ -z "$__RELEVANT" ]; then
    echo "──────────────────────────────────────────────"
    echo " docs-only change — skipping Xcode Cloud build "
    echo "──────────────────────────────────────────────"
    exit 1
  fi
fi

brew install xcodegen
xcodegen generate
