#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
swift build -c release --product HarveyMacAI
bin_dir="$(swift build -c release --show-bin-path)"
app="dist/Harvey Mac AI.app"
mkdir -p "$app/Contents/MacOS"
install -m 755 "$bin_dir/HarveyMacAI" "$app/Contents/MacOS/HarveyMacAI"
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleIdentifier</key><string>io.github.haiwei971-ui.harvey-mac-ai</string>
    <key>CFBundleExecutable</key><string>HarveyMacAI</string>
    <key>CFBundleName</key><string>Harvey Mac AI</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleVersion</key><string>1</string>
    <key>CFBundleShortVersionString</key><string>0.1.0</string>
    <key>LSMinimumSystemVersion</key><string>13.0</string>
    <key>LSUIElement</key><true/>
    <key>NSAppTransportSecurity</key>
    <dict><key>NSAllowsLocalNetworking</key><true/></dict>
</dict>
</plist>
PLIST
plutil -lint "$app/Contents/Info.plist"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
printf 'Built %s\n' "$app"
