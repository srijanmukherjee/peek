#!/usr/bin/env bash
# Bundle the SPM executable into a macOS .app.
set -euo pipefail

APP_NAME="Peek"
CONFIG="${CONFIG:-release}"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

echo "→ swift build -c $CONFIG"
swift build -c "$CONFIG"

BIN_DIR="$(swift build -c "$CONFIG" --show-bin-path)"
BIN="$BIN_DIR/$APP_NAME"
[[ -x "$BIN" ]] || { echo "executable not found: $BIN" >&2; exit 1; }

OUT_DIR="$ROOT/build"
APP="$OUT_DIR/$APP_NAME.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

cp "$BIN" "$APP/Contents/MacOS/$APP_NAME"
cp "$ROOT/Resources/Info.plist" "$APP/Contents/Info.plist"

# Optional: app icon
if [[ -f "$ROOT/Resources/AppIcon.icns" ]]; then
    cp "$ROOT/Resources/AppIcon.icns" "$APP/Contents/Resources/"
fi

# Audio resources (custom notification sounds)
shopt -s nullglob
for f in "$ROOT/Resources/"*.caf "$ROOT/Resources/"*.aiff "$ROOT/Resources/"*.wav; do
    cp "$f" "$APP/Contents/Resources/"
done
shopt -u nullglob

# Ad-hoc sign so Gatekeeper allows local launches + notification entitlements
codesign --force --deep --sign - "$APP"

echo "✓ Built $APP"
echo "  Run:  open '$APP'"
echo "  Or:   '$APP/Contents/MacOS/$APP_NAME'"
