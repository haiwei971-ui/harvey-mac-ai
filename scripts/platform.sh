#!/bin/bash
# Source from CI. Keep the deployment target fixed even when the hosted OS lags.
set -euo pipefail
version="$(sw_vers -productVersion)"
if [[ -d /Applications/Xcode_27.3.app/Contents/Developer ]]; then
  export DEVELOPER_DIR="/Applications/Xcode_27.3.app/Contents/Developer"
  echo "DEVELOPER_DIR=$DEVELOPER_DIR" >> "$GITHUB_ENV"
fi
sdk="$(xcrun --sdk macosx --show-sdk-version)"
xcodebuild -version
echo "Available toolchains"
ls -d /Applications/Xcode*.app
runtime="$(python3 - "$version" <<'PY'
import sys
print("yes" if tuple(map(int, sys.argv[1].split(".")[:2])) >= (27, 3) else "no")
PY
)"
printf 'Host macOS %s | SDK %s | deployment 27.3 | runtime eligible %s\n' "$version" "$sdk" "$runtime" | tee -a "$GITHUB_STEP_SUMMARY"
echo "runtime=$runtime" >> "$GITHUB_OUTPUT"
if [[ "$runtime" == no ]]; then
  echo "::notice::Build only. This host cannot validate the macOS 27.3+ runtime."
  echo "Compilation and archive checks only. No runtime, model, Shortcuts or Siri acceptance." >> "$GITHUB_STEP_SUMMARY"
fi
