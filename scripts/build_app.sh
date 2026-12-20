#!/usr/bin/env bash
# Builds Glide.app from the native Gemini Live sources.
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
BUILD_CFG="${1:-release}"
APP_DIR="$ROOT_DIR/build/Glide.app"

pkill -x GlideApp 2>/dev/null || true
pkill -f "glide_backend.server" 2>/dev/null || true

echo "Building GlideApp ($BUILD_CFG)..."
cd "$ROOT_DIR"
swift build -c "$BUILD_CFG"
BIN_PATH="$(swift build -c "$BUILD_CFG" --show-bin-path)/GlideApp"

rm -rf "$APP_DIR"
mkdir -p "$APP_DIR/Contents/MacOS" "$APP_DIR/Contents/Resources"
cp "$BIN_PATH" "$APP_DIR/Contents/MacOS/GlideApp"
cp "$ROOT_DIR/GlideApp/Info.plist" "$APP_DIR/Contents/Info.plist"
if [[ -f "$ROOT_DIR/GlideApp/Resources/AppIcon.icns" ]]; then
  cp "$ROOT_DIR/GlideApp/Resources/AppIcon.icns" "$APP_DIR/Contents/Resources/AppIcon.icns"
elif [[ -f "$ROOT_DIR/scripts/AppIcon.icns" ]]; then
  cp "$ROOT_DIR/scripts/AppIcon.icns" "$APP_DIR/Contents/Resources/AppIcon.icns"
fi

SIGN_IDENTITY="${GLIDE_SIGN_IDENTITY:-}"
if [[ -z "$SIGN_IDENTITY" ]]; then
  SIGN_IDENTITY="$(security find-identity -v -p codesigning 2>/dev/null | awk -F'"' '/Developer ID Application:/ {print $2; exit}' || true)"
fi
if [[ -z "$SIGN_IDENTITY" ]]; then
  SIGN_IDENTITY="$(security find-identity -v -p codesigning 2>/dev/null | awk -F'"' '/Apple Development:/ {print $2; exit}' || true)"
fi
if [[ -z "$SIGN_IDENTITY" ]]; then
  SIGN_IDENTITY="-"
fi

echo "Signing Glide.app with identity: $SIGN_IDENTITY"
SIGN_ARGS=(--force --options runtime --entitlements "$ROOT_DIR/scripts/Glide.entitlements" --sign "$SIGN_IDENTITY")
if [[ "$SIGN_IDENTITY" != "-" ]]; then
  SIGN_ARGS+=(--timestamp)
fi
codesign "${SIGN_ARGS[@]}" "$APP_DIR"
codesign --verify --deep --strict "$APP_DIR"

echo "Built $APP_DIR"
echo "Run with: open \"$APP_DIR\""
