#!/bin/sh
# Builds NotchPilot.app with swiftc (no Xcode project needed).
# Usage: ./build.sh [debug|release]   (default: release)
set -e
cd "$(dirname "$0")"
MODE="${1:-release}"
APP="build/NotchPilot.app"
OPT="-O"; [ "$MODE" = "debug" ] && OPT="-Onone -g"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

xcrun swiftc $OPT -swift-version 5 \
  -target "$(uname -m)-apple-macosx14.0" \
  -module-name NotchPilot \
  -framework AppKit -framework SwiftUI -framework AVFoundation -framework EventKit \
  -framework PDFKit -framework IOKit -framework Network -framework ServiceManagement \
  -framework UserNotifications \
  $(find Sources -name '*.swift') \
  -o "$APP/Contents/MacOS/NotchPilot"

cp Resources/Info.plist "$APP/Contents/Info.plist"
codesign --force --sign - "$APP" >/dev/null
echo "Built $APP"
