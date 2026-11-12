#!/bin/zsh
# Builds PomoTunes.app with just the Command Line Tools (no Xcode), ad-hoc signed, into dist/.
# This is a developer convenience for quick checks; the widget extension is NOT included because
# app extensions need Xcode to build and sign properly. Use Xcode (or scripts/build.sh) for the real thing.
set -euo pipefail
cd "$(dirname "$0")/.."
OUT=dist/PomoTunes.app
rm -rf "$OUT"; mkdir -p "$OUT/Contents/MacOS" "$OUT/Contents/Resources"
# Prefer the macOS 26 SDK: the 27 SDK needs SwiftUI macro plugins that only ship inside Xcode.
SDK=/Library/Developer/CommandLineTools/SDKs/MacOSX26.sdk
[ -d "$SDK" ] || SDK=$(xcrun --show-sdk-path --sdk macosx)
echo "SDK: $SDK"
# 1. The shared PomoCore package as a static library + module.
swiftc -O -parse-as-library -swift-version 5 -target arm64-apple-macosx14.0 -sdk "$SDK" \
  -module-name PomoCore -emit-module -emit-module-path dist/PomoCore.swiftmodule \
  -emit-library -static -o dist/libPomoCore.a \
  PomoCore/Sources/PomoCore/*.swift
# 2. The app.
swiftc -O -parse-as-library -swift-version 5 -target arm64-apple-macosx14.0 -sdk "$SDK" \
  -D DEBUG -I dist -L dist -lPomoCore \
  -framework AppKit -framework SwiftUI -framework WebKit -framework WidgetKit -framework UserNotifications -framework AVFoundation \
  -o "$OUT/Contents/MacOS/PomoTunes" \
  PomoTunes/*.swift PomoTunes/*/*.swift Shared/*/*.swift
cp Shared/Resources/Library/*.m4a "$OUT/Contents/Resources/"
cp PomoTunes/Resources/Shortcuts/*.shortcut "$OUT/Contents/Resources/"
# 3. The MCP helper, next to the app binary.
swiftc -O -swift-version 5 -target arm64-apple-macosx14.0 -sdk "$SDK" -o "$OUT/Contents/MacOS/pomotunes-mcp" Tools/pomotunes-mcp/main.swift
cat > "$OUT/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleExecutable</key><string>PomoTunes</string>
  <key>CFBundleIdentifier</key><string>com.brianyoung.pomotunes</string>
  <key>CFBundleName</key><string>PomoTunes</string>
  <key>CFBundleDisplayName</key><string>PomoTunes</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>0.1.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSAppleEventsUsageDescription</key><string>PomoTunes plays and pauses Spotify in step with the timer.</string>
</dict></plist>
PLIST
# Ad-hoc sign with sandbox + network (no app group here: ad-hoc builds have no Team ID).
cat > dist/dev.entitlements <<ENT
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>com.apple.security.app-sandbox</key><true/>
  <key>com.apple.security.network.client</key><true/>
  <key>com.apple.security.network.server</key><true/>
  <key>com.apple.security.automation.apple-events</key><true/>
  <key>com.apple.security.temporary-exception.apple-events</key><array><string>com.spotify.client</string></array>
</dict></plist>
ENT
codesign --force --sign - --entitlements dist/dev.entitlements "$OUT"
echo "Built $OUT"
