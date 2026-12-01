#!/bin/sh
# Builds LiveWallpaper.app next to this script and its wallpaper into ~/Projects/ascii-wallpapers.
set -e
cd "$(dirname "$0")"
APP=LiveWallpaper.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
swiftc -O -module-cache-path /tmp/swift-module-cache main.swift -o "$APP/Contents/MacOS/LiveWallpaper" -framework AppKit -framework WebKit -framework ServiceManagement -framework IOKit -framework ScreenCaptureKit -framework Accelerate -framework CoreMedia
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>CFBundleName</key><string>LiveWallpaper</string>
	<key>CFBundleIdentifier</key><string>local.live-wallpaper</string>
	<key>CFBundleExecutable</key><string>LiveWallpaper</string>
	<key>CFBundlePackageType</key><string>APPL</string>
	<key>CFBundleShortVersionString</key><string>1.0</string>
	<key>LSMinimumSystemVersion</key><string>14.0</string>
	<key>LSUIElement</key><true/>
</dict>
</plist>
PLIST
codesign --force -s - "$APP"
node build-topographic.mjs "$HOME/Projects/ascii-wallpapers"
echo "built $(pwd)/$APP"
if [ -w /Applications ]; then
	rm -rf "/Applications/$APP"
	cp -R "$APP" "/Applications/$APP"
	echo "installed /Applications/$APP"
fi
