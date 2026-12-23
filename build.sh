#!/bin/sh
# Builds NotchPilot.app with swiftc (no Xcode project needed).
# Usage: ./build.sh [debug|release]            (default: release)
#        ARCHS="arm64 x86_64" ./build.sh       (one app for Apple silicon and Intel)
set -e
cd "$(dirname "$0")"
MODE="${1:-release}"
APP="build/NotchPilot.app"
OPT="-O -wmo"; [ "$MODE" = "debug" ] && OPT="-Onone -g -D DEBUG"
JOBS="$(sysctl -n hw.ncpu)"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" build/parts

PARTS=""
for ARCH in ${ARCHS:-$(uname -m)}; do
  xcrun swiftc $OPT -j "$JOBS" -swift-version 5 \
    -target "$ARCH-apple-macosx14.0" \
    -module-name NotchPilot -file-prefix-map "$PWD=." \
    -framework AppKit -framework SwiftUI -framework AVFoundation -framework EventKit \
    -framework PDFKit -framework IOKit -framework Network -framework ServiceManagement \
    -framework UserNotifications -framework Vision -framework CoreImage -framework CoreLocation \
    -framework CoreAudio -framework Carbon \
    $(find Sources -name '*.swift') \
    -o "build/parts/NotchPilot-$ARCH"
  PARTS="$PARTS build/parts/NotchPilot-$ARCH"
done
xcrun lipo -create $PARTS -output "$APP/Contents/MacOS/NotchPilot"

cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/"
codesign --force --sign - "$APP" >/dev/null
echo "Built $APP ($(xcrun lipo -archs "$APP/Contents/MacOS/NotchPilot"))"
