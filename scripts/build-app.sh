#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

# Xcode runs the App Intents metadata processor and bundles both localizations.
xcodebuild -project Mac/HarveyMacAI.xcodeproj -scheme HarveyMenu \
  -configuration Release -destination 'platform=macOS' \
  -derivedDataPath "$PWD/.build/mac" build
product=".build/mac/Build/Products/Release/Harvey Mac AI.app"
app="dist/Harvey Mac AI.app"
mkdir -p dist
plutil -lint "$product/Contents/Info.plist"
codesign --verify --strict "$product"
python3 scripts/verify_intent.py "$product"
if [[ -e "$app" ]]; then
  previous="$(mktemp -d dist/previous.XXXXXX)"
  mv "$app" "$previous/"
  echo "Previous app moved to $previous"
fi
ditto "$product" "$app"
codesign --verify --strict "$app"
printf 'Built %s\n' "$app"
