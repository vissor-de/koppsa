#!/usr/bin/env bash
# Build Koppsa in Release and install it into /Applications.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

DERIVED="build/DerivedData"
APP_BUILT="$DERIVED/Build/Products/Release/Koppsa.app"
APP_DEST="/Applications/Koppsa.app"

# The Xcode project is generated from project.yml.
command -v xcodegen >/dev/null || { echo "xcodegen is not installed (brew install xcodegen)." >&2; exit 1; }
xcodegen generate --quiet

echo "Building Koppsa (Release)..."
xcodebuild build \
  -project Koppsa.xcodeproj \
  -scheme Koppsa \
  -configuration Release \
  -destination 'generic/platform=macOS' \
  -derivedDataPath "$DERIVED" \
  -quiet

if pgrep -x Koppsa >/dev/null; then
  echo "Quitting running Koppsa..."
  osascript -e 'tell application id "de.vissor.koppsa" to quit' || true
  for _ in $(seq 1 100); do
    pgrep -x Koppsa >/dev/null || break
    sleep 0.1
  done
  if pgrep -x Koppsa >/dev/null; then
    echo "Koppsa did not quit. Close it and run this script again." >&2
    exit 1
  fi
fi

echo "Installing to $APP_DEST..."
rm -rf "$APP_DEST"
ditto "$APP_BUILT" "$APP_DEST"
xattr -dr com.apple.quarantine "$APP_DEST" 2>/dev/null || true

PLIST="$APP_DEST/Contents/Info.plist"
VERSION=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$PLIST")
BUILD=$(/usr/libexec/PlistBuddy -c "Print :CFBundleVersion" "$PLIST")
echo "Installed Koppsa $VERSION ($BUILD)"

# Refresh macOS's icon cache for the installed app, so Finder and the Dock show the current icon.
echo "Refreshing the icon cache..."
touch "$APP_DEST"
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$APP_DEST"
killall Dock || true
