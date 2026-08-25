#!/usr/bin/env bash
#
# Builds a NOTARIZED Vox.app that passes Gatekeeper with a clean double-click.
# Signs with a Developer ID Application cert + hardened runtime, notarizes with
# Apple, and staples the ticket. Produces build/Vox.zip ready to share.
#
# One-time setup (see scripts/README-release.md):
#   1. Xcode → Settings → Accounts → Manage Certificates → + → Developer ID Application
#   2. xcrun notarytool store-credentials vox --apple-id <email> --team-id FNTHGKCGNG
#
set -euo pipefail
cd "$(dirname "$0")/.."

APP_NAME="Vox"
NOTARY_PROFILE="${VOX_NOTARY_PROFILE:-vox}"

# Build the .app + Info.plist via the normal packager first.
./scripts/make-app.sh

APP_DIR="build/${APP_NAME}.app"
ZIP_PATH="build/${APP_NAME}.zip"

# Developer ID Application identity (the one Gatekeeper trusts for distribution).
DEV_ID="${VOX_DEVID:-$(security find-identity -v -p codesigning 2>/dev/null | grep -m1 'Developer ID Application' | sed -E 's/.*\) ([0-9A-F]+) .*/\1/')}"
if [ -z "${DEV_ID}" ]; then
    echo "✗ No 'Developer ID Application' certificate found in the keychain."
    echo "  Create it: Xcode → Settings → Accounts → Manage Certificates → + → Developer ID Application"
    exit 1
fi

echo "▸ Re-signing with Developer ID (${DEV_ID}) + hardened runtime…"
codesign --force --deep --options runtime --timestamp \
    --entitlements scripts/vox.entitlements \
    --sign "${DEV_ID}" "${APP_DIR}"

echo "▸ Zipping for notarization…"
rm -f "${ZIP_PATH}"
ditto -c -k --keepParent "${APP_DIR}" "${ZIP_PATH}"

echo "▸ Notarizing (this waits for Apple, ~1-3 min)…"
xcrun notarytool submit "${ZIP_PATH}" --keychain-profile "${NOTARY_PROFILE}" --wait

echo "▸ Stapling ticket…"
xcrun stapler staple "${APP_DIR}"

# Re-zip the stapled app so the shared artifact is already notarized offline.
rm -f "${ZIP_PATH}"
ditto -c -k --keepParent "${APP_DIR}" "${ZIP_PATH}"

echo "▸ Verifying Gatekeeper…"
spctl --assess --type execute --verbose=2 "${APP_DIR}"

echo "✓ Notarizado: ${APP_DIR}  (${ZIP_PATH} pronto pra compartilhar)"
