#!/bin/zsh
# Builds the app and packages it as a disk image for sharing, without an Apple Developer account.
# The app is ad-hoc signed, not notarized: see docs/INSTALL.md for how people open it the first time.
set -euo pipefail
cd "$(dirname "$0")"

./test.sh > /dev/null
./build.sh

VERSION="$(cat VERSION)"
APP_NAME="SC2 Campaign Manager"
DMG="build/SC2-Campaign-Manager-$VERSION.dmg"
STAGE="build/dmg"

rm -rf "$STAGE" "$DMG"
mkdir -p "$STAGE"
ditto "build/$APP_NAME.app" "$STAGE/$APP_NAME.app"
ln -s /Applications "$STAGE/Applications"
cp docs/FIRST-LAUNCH.txt "$STAGE/Read Me First.txt"

hdiutil create -quiet -volname "$APP_NAME $VERSION" -srcfolder "$STAGE" -fs HFS+ -format UDZO "$DMG"
rm -rf "$STAGE"
(cd build && shasum -a 256 "$(basename "$DMG")" | tee "$(basename "$DMG").sha256")
echo "Packaged $DMG"
