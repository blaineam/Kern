#!/bin/zsh
# Xcode Cloud post-clone: skip docs-only pushes, then generate the project.
# NOTE: exiting non-zero is the ONLY way to stop an Xcode Cloud run early. A
# run that ends with the banner below is a DELIBERATE SKIP, not a broken build.
set -euo pipefail
# Stop at once when this version is already on sale (shared guard, pinned). Goes on if it can't be fetched.
if guard=$(curl -fsSL --max-time 20 https://raw.githubusercontent.com/blaineam/ark/269cfb610acf7041a0ebe5f9124fed78f88bf99e/ci/xcc-version-guard.sh); then
  bash -c "$guard" xcc-version-guard "${CI_PRIMARY_REPOSITORY_PATH:-.}" || exit 1
fi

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

# project.yml consumes two local path packages that live in sibling public repos
# (../Tether/swift/TetherKit and ../_shared/MillerSuite). A clean Xcode Cloud clone has
# neither, so fetch them next to the checkout, pinned for reproducible builds.
TETHER_REF="aed5599feb1ecf245f0068e6895514286bcea0d4"
ARK_REF="2c9d45b7a39e5b2f4bbf6e4b737370777a8bf3a6"   # blaineam/ark feat/showcase-paywall: MillerSuite with the showcase paywall (public package; the app registry ships in-app)
__SIBLINGS="$(cd "$CI_PRIMARY_REPOSITORY_PATH/.." && pwd)"
fetch_sibling() { # <dir> <url> <ref>
  rm -rf "$__SIBLINGS/$1"
  git clone --quiet "$2" "$__SIBLINGS/$1"
  git -C "$__SIBLINGS/$1" checkout --quiet "$3"
}
fetch_sibling Tether https://github.com/blaineam/Tether.git "$TETHER_REF"
fetch_sibling _shared https://github.com/blaineam/ark.git "$ARK_REF"
test -f "$__SIBLINGS/_shared/MillerSuite/Package.swift" || { echo "MillerSuite missing from Ark@$ARK_REF"; exit 1; }
test -f "$__SIBLINGS/Tether/swift/TetherKit/Package.swift" || { echo "TetherKit missing from Tether@$TETHER_REF"; exit 1; }

# The private suite registry: the MILLER_SUITE_REGISTRY_B64 Xcode Cloud secret, else the committed copy.
bash "$CI_PRIMARY_REPOSITORY_PATH/scripts/sync-suite-registry.sh" || true

brew install xcodegen
xcodegen generate
