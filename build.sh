#!/bin/bash
set -eu
cd "$(dirname "$0")"
app=build/Notch.app
mkdir -p "$app/Contents/MacOS"
cat > "$app/Contents/Info.plist" <<'PLIST'
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>Notch</string>
<key>CFBundleIdentifier</key><string>dev.baktybeeeek.Notch</string>
<key>CFBundleName</key><string>Notch</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleVersion</key><string>1</string>
<key>CFBundleShortVersionString</key><string>0.1.0</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>LSUIElement</key><true/>
</dict></plist>
PLIST
swiftc -module-cache-path "$PWD/build/cache" -target arm64-apple-macos14.0 main.swift -o "$app/Contents/MacOS/Notch"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
ditto -c -k --keepParent "$app" build/Notch-0.1.0.zip
