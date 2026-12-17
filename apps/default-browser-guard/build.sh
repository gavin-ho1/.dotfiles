#!/bin/sh
# Builds Default Browser Guard into /Applications and its checker into
# ~/Library/Application Support/DefaultBrowserGuard.
set -e
cd "$(dirname "$0")"
APP="/Applications/Default Browser Guard.app"
SUPPORT="$HOME/Library/Application Support/DefaultBrowserGuard"
mkdir -p "$SUPPORT"
osacompile -o "$SUPPORT/guard-check.scpt" guard-check.applescript
osacompile -s -o "$APP" guard-runner.applescript
/usr/libexec/PlistBuddy -c "Add :CFBundleIdentifier string com.user.default-browser-guard" "$APP/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Add :LSUIElement bool true" "$APP/Contents/Info.plist" 2>/dev/null || true
codesign --force -s - "$APP"
echo "built $APP"
echo "Grant it Accessibility in System Settings, then load ~/Library/LaunchAgents/com.user.default-browser-guard.plist"
