#!/usr/bin/env bash
# Builds a universal (Apple Silicon + Intel), ad-hoc signed "Still Active.app", a zip, and a DMG in dist/.
set -euo pipefail
cd "$(dirname "$0")/.."

APP_NAME="Still Active"
EXEC="StillActive"
VERSION=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" Resources/Info.plist)
# Ad-hoc by default (macOS asks for Accessibility again after every rebuild).
# Set to a "Developer ID Application: ..." identity for real releases.
SIGN_IDENTITY="${SIGN_IDENTITY:--}"

echo "==> Building $APP_NAME $VERSION (universal, release)"
swift build -c release --arch arm64 --arch x86_64
BIN_DIR=$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)

APP="dist/$APP_NAME.app"
rm -rf dist
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN_DIR/$EXEC" "$APP/Contents/MacOS/$EXEC"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

echo "==> Signing ($SIGN_IDENTITY)"
if [[ "$SIGN_IDENTITY" == "-" ]]; then
  codesign --force --sign - "$APP"
else
  codesign --force --options runtime --timestamp --sign "$SIGN_IDENTITY" "$APP"
fi
codesign --verify --verbose=1 "$APP"

# Release assets use unversioned names so README links to releases/latest/download/... keep working.
ZIP="dist/StillActive.zip"
ditto -c -k --keepParent "$APP" "$ZIP"

echo "==> Building disk image"
DMG="dist/StillActive.dmg"
STAGE=$(mktemp -d)
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
hdiutil create -quiet -volname "$APP_NAME $VERSION" -srcfolder "$STAGE" -ov -format UDZO "$DMG"
rm -rf "$STAGE"

echo "==> Done"
lipo -info "$APP/Contents/MacOS/$EXEC"
echo "App: $APP"
echo "Zip: $ZIP"
echo "DMG: $DMG"
