#!/bin/bash
set -e

APP_NAME="VLC Interrupter"
EXEC_NAME="VLCInterrupter"
BUNDLE="${APP_NAME}.app"

rm -rf "$BUNDLE"
mkdir -p "${BUNDLE}/Contents/MacOS"
mkdir -p "${BUNDLE}/Contents/Resources"

# Compile Swift source
swiftc main.swift -o "${BUNDLE}/Contents/MacOS/${EXEC_NAME}"

# Create Info.plist
cat > "${BUNDLE}/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key>
    <string>${APP_NAME}</string>
    <key>CFBundleDisplayName</key>
    <string>${APP_NAME}</string>
    <key>CFBundleIdentifier</key>
    <string>com.local.vlcinterrupter</string>
    <key>CFBundleVersion</key>
    <string>1.6</string>
    <key>CFBundleShortVersionString</key>
    <string>1.6</string>
    <key>CFBundleExecutable</key>
    <string>${EXEC_NAME}</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSAppSleepDisabled</key>
    <true/>
    <key>NSAppleEventsUsageDescription</key>
    <string>VLC Interrupter needs permission to check playback state and pause videos in VLC, Chrome, and Safari.</string>
</dict>
</plist>
EOF

# Ad-hoc sign so macOS permissions stick
codesign --force --deep --sign - "$BUNDLE"

echo "Built ${BUNDLE} successfully."
