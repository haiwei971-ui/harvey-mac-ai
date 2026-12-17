#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

# Xcode runs the App Intents metadata processor and bundles both localizations.
team="${HARVEY_TEAM_ID:-}"
if [[ -n "$team" ]]; then
  if ! [[ "$team" =~ ^[A-Z0-9]{10}$ ]]; then
    echo "Expected a ten-character Apple development team ID" >&2
    exit 64
  fi
  set -- "DEVELOPMENT_TEAM=$team" "CODE_SIGN_STYLE=Automatic" "CODE_SIGN_IDENTITY=Apple Development"
else
  set --
fi
xcodebuild -project Mac/HarveyMacAI.xcodeproj -scheme HarveyMenu \
  -configuration Release -destination 'platform=macOS' \
  -derivedDataPath "$PWD/.build/mac" "$@" build
product=".build/mac/Build/Products/Release/Harvey Mac AI.app"
app="dist/Harvey Mac AI.app"
mkdir -p dist
plutil -lint "$product/Contents/Info.plist"
codesign --verify --strict "$product"
if [[ -n "$team" ]]; then
  codesign -dv --verbose=4 "$product" 2>&1 | grep -Fx "TeamIdentifier=$team"
else
  echo "Ad hoc build. Native Shortcuts execution may be unavailable without a signing team."
fi
python3 scripts/verify_intent.py "$product"
python3 scripts/check_deployment.py "$product"
if [[ -e "$app" ]]; then
  previous="$(mktemp -d dist/previous.XXXXXX)"
  mv "$app" "$previous/"
  echo "Previous app moved to $previous"
fi
ditto "$product" "$app"
codesign --verify --strict "$app"
printf 'Built %s\n' "$app"
