#!/bin/bash
# Builds SiliconVirt.app from the Swift package and signs it with the virtualization entitlement.
#
#   scripts/make-app.sh                 # release build, ad-hoc signed
#   SIGN_IDENTITY="Developer ID ..." scripts/make-app.sh
set -euo pipefail

cd "$(dirname "$0")/.."
CONFIG="${CONFIG:-release}"
SIGN_IDENTITY="${SIGN_IDENTITY:--}"
APP="dist/SiliconVirt.app"

swift build -c "$CONFIG" --product SiliconVirt
BIN_DIR="$(swift build -c "$CONFIG" --show-bin-path)"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN_DIR/SiliconVirt" "$APP/Contents/MacOS/SiliconVirt"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

codesign --force --sign "$SIGN_IDENTITY" \
    --entitlements Resources/SiliconVirt.entitlements \
    "$APP"
codesign --verify --strict --verbose=2 "$APP"
echo "Built $APP"
