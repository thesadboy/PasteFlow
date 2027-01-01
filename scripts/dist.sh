#!/bin/bash
set -euo pipefail

DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )/.." && pwd )"
cd "$DIR"

APP_NAME="PasteFlow"
APP_BUNDLE="$DIR/build/$APP_NAME.app"
DIST_DIR="$DIR/dist"
DMG_NAME="$APP_NAME.dmg"
DMG_PATH="$DIST_DIR/$DMG_NAME"
STAGING="$DIST_DIR/staging"
SKIP_TESTS="${SKIP_TESTS:-0}"

# Step 0: Run unit tests unless skipped
if [[ "$SKIP_TESTS" != "1" ]]; then
    echo "🧪 [0/5] Running unit tests (swift test)..."
    swift test
else
    echo "⏭️  [0/5] Skipping unit tests (SKIP_TESTS=1)"
fi

# Step 1: Build
"$DIR/scripts/build.sh"

# Step 2: Prepare dist directory
echo "🗂  Preparing distribution staging..."
rm -rf "$DIST_DIR"
mkdir -p "$STAGING"

cp -R "$APP_BUNDLE" "$STAGING/$APP_NAME.app"
ln -s /Applications "$STAGING/Applications"

# Step 3: Create DMG
echo "💿 [5/5] Creating DMG..."
hdiutil create \
    -volname "$APP_NAME" \
    -srcfolder "$STAGING" \
    -ov \
    -format UDZO \
    -imagekey zlib-level=9 \
    "$DMG_PATH" 2>/dev/null

rm -rf "$STAGING"
echo "🧹 Cleaning up build artifacts..."
rm -rf "$DIR/build"

echo ""
echo "✅ DMG created at: $DMG_PATH"
echo "   Size:   $(du -sh "$DMG_PATH" | cut -f1)"
echo "   SHA256: $(shasum -a 256 "$DMG_PATH" | awk '{print $1}')"
