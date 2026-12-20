#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_PATH="$ROOT_DIR/build/Glide.app"
DMG_PATH="$ROOT_DIR/build/Glide.dmg"
RW_DMG_PATH="$ROOT_DIR/build/Glide-rw.dmg"
STAGE_DIR="$ROOT_DIR/build/dmg_staging"
RES_DIR="$ROOT_DIR/GlideApp/Resources"
VOL_NAME="Glide"

# Ensure any prior mounted Glide image is detached cleanly before staging
if [[ -d "/Volumes/$VOL_NAME" ]]; then
  hdiutil detach "/Volumes/$VOL_NAME" -force >/dev/null 2>&1 || true
fi

echo "Drawing the pointer logo and DMG artwork..."
ASSET_DIR="$ROOT_DIR/build/assets"
rm -rf "$ASSET_DIR"
mkdir -p "$ASSET_DIR"
swift "$ROOT_DIR/scripts/make_assets.swift" "$ASSET_DIR"
iconutil -c icns "$ASSET_DIR/AppIcon.iconset" -o "$RES_DIR/AppIcon.icns"
cp "$RES_DIR/AppIcon.icns" "$ROOT_DIR/scripts/AppIcon.icns"
cp "$ASSET_DIR/AppIcon_preview.png" "$RES_DIR/AppIcon_preview.png"
cp "$ASSET_DIR/dmg_background.png" "$RES_DIR/dmg_background.png"
cp "$ASSET_DIR/dmg_background@2x.png" "$RES_DIR/dmg_background@2x.png"

# A TIFF with both scales stays sharp on Retina and lines up with the 700x440 window.
BACKGROUND="$ASSET_DIR/background.tiff"
if command -v tiffutil >/dev/null 2>&1; then
  tiffutil -cathidpicheck "$ASSET_DIR/dmg_background.png" "$ASSET_DIR/dmg_background@2x.png" -out "$BACKGROUND"
else
  cp "$ASSET_DIR/dmg_background@2x.png" "$ASSET_DIR/background.png"
  sips -s dpiWidth 144 -s dpiHeight 144 "$ASSET_DIR/background.png" >/dev/null
  BACKGROUND="$ASSET_DIR/background.png"
fi

"$ROOT_DIR/scripts/build_app.sh" release

rm -rf "$STAGE_DIR" "$DMG_PATH" "$RW_DMG_PATH"
mkdir -p "$STAGE_DIR/.background"
ditto "$APP_PATH" "$STAGE_DIR/Glide.app"
ln -s /Applications "$STAGE_DIR/Applications"
cp "$BACKGROUND" "$STAGE_DIR/.background/$(basename "$BACKGROUND")"
cp "$RES_DIR/AppIcon.icns" "$STAGE_DIR/.VolumeIcon.icns"

# Create writable DMG so Finder can style the window layout and write .DS_Store
hdiutil create \
  -volname "$VOL_NAME" \
  -srcfolder "$STAGE_DIR" \
  -fs HFS+ \
  -fsargs "-c c=64,a=16,e=16" \
  -format UDRW \
  -size 160m \
  "$RW_DMG_PATH"

rm -rf "$STAGE_DIR"

ATTACH_OUT="$(hdiutil attach -readwrite -noverify -noautoopen "$RW_DMG_PATH")"
MOUNT_DIR="$(echo "$ATTACH_OUT" | awk -F'\t' '/\/Volumes\// {print $NF; exit}')"

if [[ -z "$MOUNT_DIR" || ! -d "$MOUNT_DIR" ]]; then
  echo "Failed to mount temporary writable DMG" >&2
  exit 1
fi

cp "$RES_DIR/AppIcon.icns" "$MOUNT_DIR/.VolumeIcon.icns"

if command -v SetFile >/dev/null 2>&1; then
  SetFile -a C "$MOUNT_DIR" || true
  SetFile -a V "$MOUNT_DIR/.background" || true
  SetFile -a V "$MOUNT_DIR/.VolumeIcon.icns" || true
fi

# Style the Finder DMG window (700x440 backdrop, hidden chrome, centered drop zones)
osascript <<EOF || echo "Note: Finder AppleScript layout skipped (permissions or headless mode)"
tell application "Finder"
  tell disk "$VOL_NAME"
    open
    set current view of container window to icon view
    set toolbar visible of container window to false
    set statusbar visible of container window to false
    try
      set pathbar visible of container window to false
    end try
    set the bounds of container window to {140, 140, 840, 580}
    set viewOptions to the icon view options of container window
    set arrangement of viewOptions to not arranged
    set icon size of viewOptions to 108
    set text size of viewOptions to 13
    set background picture of viewOptions to file ".background:$(basename "$BACKGROUND")"
    set position of item "Glide.app" of container window to {185, 228}
    set position of item "Applications" of container window to {515, 228}
    close
    open
    update without registering applications
    delay 1
    close
  end tell
end tell
EOF

sync
sleep 1
hdiutil detach "$MOUNT_DIR" -force >/dev/null 2>&1 || hdiutil detach "$MOUNT_DIR"

echo "Compressing stylized DMG -> $DMG_PATH..."
hdiutil convert "$RW_DMG_PATH" -format UDZO -imagekey zlib-level=9 -o "$DMG_PATH"
rm -f "$RW_DMG_PATH"

SIGN_IDENTITY="${GLIDE_SIGN_IDENTITY:-}"
if [[ -z "$SIGN_IDENTITY" ]]; then
  SIGN_IDENTITY="$(security find-identity -v -p codesigning 2>/dev/null | awk -F'"' '/Developer ID Application:/ {print $2; exit}' || true)"
fi
if [[ -z "$SIGN_IDENTITY" ]]; then
  SIGN_IDENTITY="$(security find-identity -v -p codesigning 2>/dev/null | awk -F'"' '/Apple Development:/ {print $2; exit}' || true)"
fi
if [[ -n "$SIGN_IDENTITY" ]]; then
  codesign --force --timestamp --sign "$SIGN_IDENTITY" "$DMG_PATH"
fi

hdiutil verify "$DMG_PATH"
ls -lh "$DMG_PATH"
echo "Created stylized DMG: $DMG_PATH"
