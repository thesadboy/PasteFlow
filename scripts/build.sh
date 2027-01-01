#!/bin/bash
set -euo pipefail

DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )/.." && pwd )"
cd "$DIR"

if [[ -z "${CODESIGN_IDENTITY:-}" ]]; then
    if security find-identity -v -p codesigning 2>/dev/null | grep -q '"local dev"'; then
        CODESIGN_IDENTITY="local dev"
    else
        CODESIGN_IDENTITY="-"
    fi
fi

echo "🔨 [1/4] Compiling PasteFlow with Swift (Release mode)..."
swift build -c release

BIN_PATH="$(swift build -c release --show-bin-path)/PasteFlow"
if [[ ! -f "$BIN_PATH" ]]; then
    echo "❌ Binary not found at $BIN_PATH" >&2
    exit 1
fi

APP_BUNDLE="build/PasteFlow.app"
CONTENTS="$APP_BUNDLE/Contents"
MACOS="$CONTENTS/MacOS"
RESOURCES="$CONTENTS/Resources"

echo "📦 [2/4] Assembling macOS .app Bundle..."
rm -rf "$APP_BUNDLE"
mkdir -p "$MACOS" "$RESOURCES"

cp "$BIN_PATH" "$MACOS/PasteFlow"
chmod +x "$MACOS/PasteFlow"

cp "Resources/Info.plist" "$CONTENTS/Info.plist"

if [[ -f "Resources/Assets/AppIcon.icns" ]]; then
    cp "Resources/Assets/AppIcon.icns" "$RESOURCES/AppIcon.icns"
elif [[ -f "AppIcon.icns" ]]; then
    cp "AppIcon.icns" "$RESOURCES/AppIcon.icns"
fi

echo "✂️  Stripping debug symbols..."
strip -x "$MACOS/PasteFlow" 2>/dev/null || true

echo "🔏 [3/4] Code signing bundle (identity: ${CODESIGN_IDENTITY})..."
codesign --force --deep --sign "${CODESIGN_IDENTITY}" "$APP_BUNDLE"

echo "✅ [4/4] Successfully built PasteFlow.app at: $DIR/$APP_BUNDLE"
