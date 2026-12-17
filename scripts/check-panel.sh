#!/bin/bash
# Only exercise the window components on an isolated desktop. The shipping
# executable and every app launch check still require macOS 27.3 or newer.
set -euo pipefail
cd "$(dirname "$0")/.."
[[ "$RUNNER_ENVIRONMENT" == github-hosted && "$GITHUB_ACTIONS" == true ]]
work="$(mktemp -d "$RUNNER_TEMP/harvey-panel.XXXXXX")"
xcrun swiftc -parse-as-library -whole-module-optimization -module-name HarveyCore \
    -emit-module -emit-module-path "$work/HarveyCore.swiftmodule" \
    -emit-object Sources/HarveyCore/*.swift -o "$work/core.o"
ui=Sources/HarveyMacAI
# Exercise the real delegate under a separate test-only bundle identifier.
# No app entry point, command line processing or shortcut registration.
bundle="$work/HarveyPanelCheck.app"
mkdir -p "$bundle/Contents/MacOS"
python3 - "$bundle/Contents/Info.plist" <<'PYTHON'
import plistlib, sys
with open(sys.argv[1], "wb") as out:
    plistlib.dump(dict(CFBundleIdentifier="org.example.harvey-panel-check",
                       CFBundleExecutable="HarveyPanelCheck", CFBundleName="HarveyPanelCheck",
                       CFBundlePackageType="APPL"), out)
PYTHON
xcrun swiftc -parse-as-library -I "$work" "$work/core.o" scripts/PanelCheck.swift \
    "$ui"/{DesktopApplication,TextService,SelectionEditor,PanelWindow,Panel,Provider,APICommandRow,Language,Keychain,AskLocalModelIntent}.swift \
    -o "$bundle/Contents/MacOS/HarveyPanelCheck"
codesign --force --sign - "$bundle"
touch "$work/out" "$work/err"
open -n -W --stdout "$work/out" --stderr "$work/err" "$bundle"
cat "$work/out" "$work/err"
grep -q '^PASS panel retained URL' "$work/out"
grep -q '^PASS background switch' "$work/out"
grep -q '^PASS explicit close' "$work/out"
grep -q '^PASS six red-button closes' "$work/out"
grep -q '^PASS Quit menu terminated' "$work/out"
