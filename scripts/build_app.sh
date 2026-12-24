#!/bin/bash
# Builds build/Etcetera.app, ready to double-click.
set -euo pipefail
cd "$(dirname "$0")/.."

app="build/Etcetera.app"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

# The icon and the app don't depend on each other.
(swift scripts/make_icon.swift "$work/AppIcon.iconset" && iconutil -c icns "$work/AppIcon.iconset" -o "$work/AppIcon.icns") &
icon=$!
swift build -c release --product Etcetera --scratch-path .build/app
binary="$(swift build -c release --product Etcetera --scratch-path .build/app --show-bin-path)/Etcetera"

rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$binary" "$app/Contents/MacOS/Etcetera"
cp -R Samples/Invoices "$app/Contents/Resources/Invoices"

wait "$icon"
cp "$work/AppIcon.icns" "$app/Contents/Resources/AppIcon.icns"

cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key><string>Etcetera</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>CFBundleIdentifier</key><string>dev.etcetera.demo</string>
    <key>CFBundleName</key><string>Etcetera</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>0.1</string>
    <key>CFBundleVersion</key><string>1</string>
    <key>LSMinimumSystemVersion</key><string>15.0</string>
    <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST

# Signed for this Mac only. Sharing it with others needs a Developer ID.
codesign --force --sign - "$app"
echo "Built $app"
