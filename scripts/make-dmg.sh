#!/bin/zsh
# Builds the Release app and packages it as build/TransPop.dmg: a disk image with
# TransPop.app and a shortcut to /Applications, so users can drag the app in.
#
# Usage: scripts/make-dmg.sh
# Uses only tools that ship with macOS and Xcode (xcodebuild, hdiutil, ditto).
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BUILD="$ROOT/build"
DERIVED="$BUILD/DerivedData"
APP="$DERIVED/Build/Products/Release/TransPop.app"
STAGING="$BUILD/dmg-staging"
DMG="$BUILD/TransPop.dmg"

echo "Building Release…"
xcodebuild -project "$ROOT/TransPop.xcodeproj" -scheme TransPop -configuration Release \
  -derivedDataPath "$DERIVED" build -quiet

VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP/Contents/Info.plist")"
echo "Packaging TransPop $VERSION…"

rm -rf "$STAGING" "$DMG"
mkdir -p "$STAGING"
ditto "$APP" "$STAGING/TransPop.app"
ln -s /Applications "$STAGING/Applications"

hdiutil create -volname "TransPop $VERSION" -srcfolder "$STAGING" -ov -format UDZO "$DMG" -quiet
rm -rf "$STAGING"

echo "Created $DMG ($(du -h "$DMG" | cut -f1))"
