#!/bin/sh
# Builds Wallpaper Switcher.app next to this script and installs it in /Applications.
set -e
cd "$(dirname "$0")"
APP="Wallpaper Switcher.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
swiftc -O -module-cache-path /tmp/swift-module-cache main.swift -o "$APP/Contents/MacOS/WallpaperSwitcher" -framework AppKit -framework Carbon -framework ServiceManagement
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>CFBundleName</key><string>Wallpaper Switcher</string>
	<key>CFBundleIdentifier</key><string>local.wallpaper-switcher</string>
	<key>CFBundleExecutable</key><string>WallpaperSwitcher</string>
	<key>CFBundlePackageType</key><string>APPL</string>
	<key>CFBundleShortVersionString</key><string>1.0</string>
	<key>LSMinimumSystemVersion</key><string>14.0</string>
	<key>LSUIElement</key><true/>
</dict>
</plist>
PLIST
codesign --force -s - "$APP"
echo "built $(pwd)/$APP"
if [ -w /Applications ]; then
	rm -rf "/Applications/$APP"
	cp -R "$APP" "/Applications/$APP"
	echo "installed /Applications/$APP"
fi
