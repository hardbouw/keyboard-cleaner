#!/bin/bash
# Usage: ./build.sh [release|debug]   Output: build/<config>/Keyboard Cleaner.app
set -euo pipefail
cd "$(dirname "$0")"
CONFIG="${1:-release}"
BUILD=(swift build -c "$CONFIG" --scratch-path ".build/$CONFIG")  # separate caches allow parallel builds
"${BUILD[@]}"
APP="build/$CONFIG/Keyboard Cleaner.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$("${BUILD[@]}" --show-bin-path)/KeyboardCleaner" "$APP/Contents/MacOS/"
if [ ! -f build/AppIcon.icns ]; then
  swift scripts/icon.swift build/AppIcon.iconset
  iconutil -c icns build/AppIcon.iconset -o build/AppIcon.icns
fi
cp build/AppIcon.icns "$APP/Contents/Resources/"
cat > "$APP/Contents/Info.plist" <<'P'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>local.keyboardcleaner</string>
<key>CFBundleName</key><string>Keyboard Cleaner</string>
<key>CFBundleExecutable</key><string>KeyboardCleaner</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>1.0</string>
<key>CFBundleVersion</key><string>1</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
P
# A real certificate keeps the Accessibility permission valid across rebuilds.
IDENTITY="$(security find-identity -v -p codesigning | awk '/Apple Development/{print $2; exit}')"
codesign --force --options runtime --sign "${IDENTITY:--}" "$APP"
codesign --verify --strict "$APP"
echo "Built $APP"
