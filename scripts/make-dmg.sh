#!/bin/zsh
# Builds the Release app and packages it as build/TransPop.dmg: a disk image with
# TransPop.app and a shortcut to /Applications, so users can drag the app in.
#
# Usage: scripts/make-dmg.sh
# Uses only tools that ship with macOS and Xcode (xcodebuild, hdiutil, ditto).
#
# The app is signed ad hoc on purpose: a developer certificate would embed the signer's Apple ID
# and team ID in the published app. (Gatekeeper treats both the same for apps that aren't
# notarized.) Uses its own derived-data folder so it never reuses a developer-signed build.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BUILD="$ROOT/build"
DERIVED="$BUILD/DerivedData-dmg"
APP="$DERIVED/Build/Products/Release/TransPop.app"
STAGING="$BUILD/dmg-staging"
DMG="$BUILD/TransPop.dmg"

echo "Building Release…"
xcodebuild -project "$ROOT/TransPop.xcodeproj" -scheme TransPop -configuration Release \
  -derivedDataPath "$DERIVED" build -quiet \
  CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM=

if codesign -dvv "$APP" 2>&1 | grep -q -E '^(Authority|TeamIdentifier=[A-Z0-9])'; then
  echo "error: the app carries a developer identity; refusing to package it" >&2
  exit 1
fi

VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP/Contents/Info.plist")"
echo "Packaging TransPop $VERSION…"

rm -rf "$STAGING" "$DMG"
mkdir -p "$STAGING"
ditto "$APP" "$STAGING/TransPop.app"
ln -s /Applications "$STAGING/Applications"

hdiutil create -volname "TransPop $VERSION" -srcfolder "$STAGING" -ov -format UDZO "$DMG" -quiet
rm -rf "$STAGING"

echo "Created $DMG ($(du -h "$DMG" | cut -f1)), signed ad hoc"
