#!/bin/bash
# Source from CI. Keep the deployment target fixed even when the hosted OS lags.
set -euo pipefail
version="$(sw_vers -productVersion)"
selected="$(python3 - <<'PYTHON'
import re
from pathlib import Path
choices = []
for item in Path('/Applications').glob('Xcode_*.app'):
    match = re.fullmatch(r"Xcode_(\d+(?:\.\d+){1,2})\.app", item.name)
    if match:
        choices.append((tuple(map(int, match.group(1).split('.'))), item))
print(max(choices)[1] / 'Contents' / 'Developer' if choices else '/Applications/Xcode.app/Contents/Developer')
PYTHON
)"
export DEVELOPER_DIR="$selected"
echo "Selected $DEVELOPER_DIR"
echo "DEVELOPER_DIR=$DEVELOPER_DIR" >> "$GITHUB_ENV"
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
  echo "The app is cross-compiled only. Host-side library tests are separate from app, model, Shortcuts and Siri acceptance." >> "$GITHUB_STEP_SUMMARY"
fi

python3 - "$sdk" >> "$GITHUB_OUTPUT" <<'PYTHON'
import sys
print("sdk_ok=" + ("yes" if tuple(map(int, sys.argv[1].split(".")[:2])) >= (27, 3) else "no"))
PYTHON
