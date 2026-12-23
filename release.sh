#!/bin/bash
# Tests, builds and zips the app into releases/mac/ (replacing the older zip).
set -euo pipefail
cd "$(dirname "$0")"
swift test --scratch-path .build/debug
./build.sh release
APP="build/release/Keyboard Cleaner.app"
VERSION="$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$APP/Contents/Info.plist")"
mkdir -p releases/mac
rm -f releases/mac/KeyboardCleaner-*.zip
ditto -c -k --keepParent "$APP" "releases/mac/KeyboardCleaner-$VERSION-mac-$(uname -m).zip"
ls -l releases/mac
