#!/usr/bin/env bash
# Build a release .zip and (optionally) publish a GitHub release.
#
# Usage:
#   ./scripts/release.sh                 # build + zip into build/, print next steps
#   ./scripts/release.sh --publish       # also run `gh release create`
#   ./scripts/release.sh v0.2.0          # tag override (else read from Info.plist)
#   ./scripts/release.sh v0.2.0 --publish
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

PUBLISH=0
TAG=""
for arg in "$@"; do
    case "$arg" in
        --publish) PUBLISH=1 ;;
        v*) TAG="$arg" ;;
        *) echo "unknown arg: $arg" >&2; exit 1 ;;
    esac
done

# Default tag from CFBundleShortVersionString in Info.plist
if [[ -z "$TAG" ]]; then
    VERSION=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$ROOT/Resources/Info.plist")
    TAG="v$VERSION"
fi

echo "→ Building bundle"
"$ROOT/scripts/bundle.sh"

APP="$ROOT/build/Peek.app"
ZIP="$ROOT/build/Peek-$TAG.zip"
[[ -d "$APP" ]] || { echo "missing $APP" >&2; exit 1; }

echo "→ Zipping $ZIP"
rm -f "$ZIP"
# `ditto` preserves macOS metadata + codesign; `zip` can break ad-hoc signatures.
ditto -c -k --sequesterRsrc --keepParent "$APP" "$ZIP"

SHA=$(shasum -a 256 "$ZIP" | awk '{print $1}')
SIZE=$(du -h "$ZIP" | awk '{print $1}')

echo ""
echo "✓ $ZIP ($SIZE)"
echo "  sha256: $SHA"
echo ""

if [[ "$PUBLISH" -eq 1 ]]; then
    command -v gh >/dev/null || { echo "gh not installed" >&2; exit 1; }
    echo "→ gh release create $TAG"
    gh release create "$TAG" "$ZIP" \
        --title "$TAG" \
        --generate-notes
else
    echo "Next step (manual):"
    echo "  gh release create $TAG '$ZIP' --title '$TAG' --generate-notes"
fi
