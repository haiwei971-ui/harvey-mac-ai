#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
source_dir="$1"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
prepared="$work/input"
python3 Lab/prepare.py prepare "$source_dir" "$prepared"
target=arm64-apple-macos27.3
app="$work/Harvey Siri Lab.app"
contents="$app/Contents"
helper="$contents/Helpers/MacLocationHelper"
bin="$contents/MacOS/HarveySiriLab"
mkdir -p "$contents"/{MacOS,Resources,Helpers}
xcrun swift Lab/Icon.swift "$work/HarveyLab.iconset"
iconutil -c icns "$work/HarveyLab.iconset" -o "$contents/Resources/HarveyLab.icns"
test -s "$contents/Resources/HarveyLab.icns"
cp Lab/Info.plist "$contents/Info.plist"
cp "$prepared/MacOverseas-LICENSE" Lab/upstream.json "$contents/Resources/"
cp -R "$prepared/enableMacosAI" "$contents/Resources/"
for script in "$prepared/enableMacosAI/"*.sh; do /bin/bash -n "$script"; done
flags=(-swift-version 5 -target "$target" -O -whole-module-optimization)
xcrun swiftc "${flags[@]}" "$prepared/LocationCore.swift" "$prepared/main.swift" -o "$helper"
codesign --force --sign - --identifier io.github.haiwei971-ui.harvey-siri-lab.location --options runtime "$helper"
python3 Lab/prepare.py pin "$prepared" "$helper"
files=(Lab/{Plan,Hardware,HarveyLab,LabView,Operations}.swift "$prepared/Engine.swift" "$prepared/Pins.swift")
xcrun swiftc "${flags[@]}" -parse-as-library "${files[@]}" -o "$bin"
codesign --force --sign - --options runtime "$app"
codesign --verify --strict "$app"
codesign --verify --strict "$helper"
python3 scripts/check_deployment.py "$app"
for f in "$bin" "$helper"; do
  lipo "$f" -verify_arch arm64
  xcrun vtool -show-build "$f" | grep -Eq 'minos 27\.3$'
done
if [[ "${GITHUB_ACTIONS:-}" = true && "${RUNNER_ENVIRONMENT:-}" = github-hosted ]]; then
  # Never call the real mutation adapter on CI. Probe a disposable copy.
  xcrun swiftc -D LAB_TEST -swift-version 5 -parse-as-library "${files[@]}" Lab/Check.swift -o "$work/check"
  xcrun swiftc -swift-version 5 -parse-as-library "$prepared/LocationCore.swift" Lab/RecoveryCheck.swift -o "$work/recovery"
  "$work/recovery"
  ditto "$app" "$work/fixture.app"
  "$work/check" "$work/fixture.app" --window | tee "$work/check.log"
  grep -q '^PASS read-only host window' "$work/check.log"
fi
mkdir -p dist
cd dist
ditto -c -k --keepParent "$app" HarveySiriLab-arm64.zip
ditto -x -k HarveySiriLab-arm64.zip "$work/out"
copy="$work/out/Harvey Siri Lab.app"
codesign --verify --strict "$copy"
codesign --verify --strict "$copy/Contents/Helpers/MacLocationHelper"
diff -qr "$app" "$copy"
shasum -a 256 "$bin" "$helper"
shasum -a 256 HarveySiriLab-arm64.zip | tee SHA256SUMS
shasum -a 256 -c SHA256SUMS
echo "PASS lab signature, arm64, deployment, archive and extracted copy"
