#!/usr/bin/env bash
# Signs are done by build_dmg.sh. This submits the DMG to Apple and staples the ticket.
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
DMG_PATH="${1:-$ROOT_DIR/build/Glide.dmg}"
PROFILE="${GLIDE_NOTARY_PROFILE:-glide}"

if [[ ! -f "$DMG_PATH" ]]; then
  echo "Missing $DMG_PATH" >&2
  exit 1
fi

echo "Submitting $DMG_PATH to Apple notary service..."
xcrun notarytool submit "$DMG_PATH" --keychain-profile "$PROFILE" --wait

echo "Stapling notarization ticket..."
xcrun stapler staple "$DMG_PATH"
xcrun stapler validate "$DMG_PATH"
spctl --assess --type open --context context:primary-signature -vv "$DMG_PATH"

cp "$DMG_PATH" "$ROOT_DIR/docs/Glide.dmg"
echo "Notarized DMG ready: $DMG_PATH"
