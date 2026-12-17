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
xcrun swiftc -parse-as-library -I "$work" "$work/core.o" scripts/PanelCheck.swift \
    "$ui"/{PanelWindow,Panel,Provider,APICommandRow,Language,Keychain,AskLocalModelIntent}.swift \
    -o "$work/HarveyPanelCheck"
"$work/HarveyPanelCheck"
