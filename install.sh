#!/bin/sh
# Builds NotchPilot, puts it in your Applications folder and opens it.
# An older copy is moved to the Trash. Your settings are kept.
set -e
cd "$(dirname "$0")"
APP="/Applications/NotchPilot.app"

if [ "$(sw_vers -productVersion | cut -d. -f1)" -lt 14 ]; then
  echo "NotchPilot needs macOS 14 or later."; exit 1
fi
if ! xcrun --find swiftc >/dev/null 2>&1; then
  echo "NotchPilot needs Apple's Command Line Tools. A window opens now: press Install,"
  echo "then run ./install.sh again when it has finished."
  xcode-select --install 2>/dev/null || true
  exit 1
fi

echo "Building NotchPilot. This takes about a minute..."
./build.sh

if [ -e "$APP" ]; then
  pkill -f "^$APP/Contents/MacOS/NotchPilot" 2>/dev/null && sleep 1
  mv "$APP" "$HOME/.Trash/NotchPilot $(date +%Y-%m-%d\ %H.%M.%S).app"
  echo "Moved the older copy to the Trash."
fi
ditto build/NotchPilot.app "$APP"
open "$APP"
echo "Done. Move the pointer to your notch."
