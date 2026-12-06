#!/bin/zsh
# Builds "SC2 Campaign Manager.app" into ./build using the Swift command-line tools (no Xcode needed).
set -euo pipefail
cd "$(dirname "$0")"

APP_NAME="SC2 Campaign Manager"
APP="build/$APP_NAME.app"
VERSION="$(cat VERSION)"
# GitHub "owner/repo" whose releases the app checks for updates (empty = no update checks).
# Set by the release workflow; for a local build: GITHUB_REPO=owner/repo ./build.sh
UPDATE_REPO="${GITHUB_REPO:-}"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

ARCHS=(arm64 x86_64)
BINS=()
for arch in $ARCHS; do
  out="build/CCM-$arch"
  swiftc -O -swift-version 5 -parse-as-library \
    -target "$arch-apple-macos13.0" \
    -o "$out" Sources/Core/*.swift Sources/App/*.swift
  BINS+=("$out")
done
lipo -create -output "$APP/Contents/MacOS/CCM" $BINS
rm -f $BINS

cp LICENSE "$APP/Contents/Resources/LICENSE.txt"
# The icon is drawn in code (tools/make-icon.swift), so no image file is kept in the repository.
icon_tmp="$(mktemp -d)"
swiftc -o "$icon_tmp/make-icon" tools/make-icon.swift
"$icon_tmp/make-icon" "$icon_tmp/AppIcon.iconset"
iconutil -c icns -o "$APP/Contents/Resources/AppIcon.icns" "$icon_tmp/AppIcon.iconset"
rm -rf "$icon_tmp"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>$APP_NAME</string>
  <key>CFBundleDisplayName</key><string>$APP_NAME</string>
  <key>CFBundleIdentifier</key><string>local.unofficial.sc2-campaign-manager</string>
  <key>CFBundleExecutable</key><string>CCM</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$VERSION</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CCMUpdateRepo</key><string>$UPDATE_REPO</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.games</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSHumanReadableCopyright</key><string>Unofficial Mac port. Based on SC2CCM, Copyright (c) 2022 by 7thAce and GiantGrantGames (MIT licence).</string>
</dict>
</plist>
PLIST

codesign --force --deep --sign - "$APP"
echo "Built $APP ($VERSION${UPDATE_REPO:+, updates from $UPDATE_REPO})"
