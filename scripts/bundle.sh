#!/bin/bash
# Builds dist/BlinkCursor.app and dist/BlinkCursor.zip.
# Usage: scripts/bundle.sh [version]
# Set SIGN_IDENTITY to a code-signing certificate name. Without it the app is signed ad hoc,
# and macOS may ask for its permissions again after every build.
set -euo pipefail
cd "$(dirname "$0")/.."

version="${1:-0.0.0}"
app="dist/BlinkCursor.app"

swift build -c release --product BlinkCursor
rm -rf dist
mkdir -p "$app/Contents/MacOS"
cp "$(swift build -c release --show-bin-path)/BlinkCursor" "$app/Contents/MacOS/"

cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleIdentifier</key><string>io.github.jomosquito.blinkcursor</string>
    <key>CFBundleName</key><string>BlinkCursor</string>
    <key>CFBundleExecutable</key><string>BlinkCursor</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>$version</string>
    <key>CFBundleVersion</key><string>${GITHUB_RUN_NUMBER:-1}</string>
    <key>LSMinimumSystemVersion</key><string>26.0</string>
    <key>NSHighResolutionCapable</key><true/>
    <key>NSCameraUsageDescription</key><string>BlinkCursor watches your eyes to move the cursor. Video stays on this Mac and is never saved.</string>
</dict>
</plist>
PLIST
plutil -lint "$app/Contents/Info.plist"

codesign --force --sign "${SIGN_IDENTITY:--}" "$app"
codesign --verify --strict "$app"
codesign -d -r- "$app"
ditto -c -k --keepParent "$app" dist/BlinkCursor.zip
