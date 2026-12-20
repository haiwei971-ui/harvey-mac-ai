#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
source_dir="$1"
work="$(mktemp -d)"
dist="$PWD/dist"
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
files=(Lab/{Plan,Partner,PartnerPreferences,Hardware,HarveyLab,LabView,NativeEditor,NativeSettings,Operations,UserSession}.swift "$prepared/Engine.swift" "$prepared/Pins.swift")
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
  python3 Lab/public_sdk.py
  # Never call the real mutation adapter on CI. Probe a disposable copy.
  xcrun swiftc -D LAB_TEST -swift-version 5 -parse-as-library "${files[@]}" Lab/Check.swift Lab/PartnerCheck.swift -o "$work/check"
  xcrun swiftc -swift-version 5 -parse-as-library "$prepared/LocationCore.swift" Lab/RecoveryCheck.swift -o "$work/recovery"
  "$work/recovery"
  ditto "$app" "$work/fixture.app"
  "$work/check" "$work/fixture.app" --window | tee "$work/check.log"
  grep -q '^PASS mainland 27.3 no writes' "$work/check.log"
  grep -q '^PASS 144 native cases' "$work/check.log"
  grep -q '^PASS 4320 policy/cache/UI cases' "$work/check.log"
  grep -q '^PASS 720 session retry cases' "$work/check.log"
  grep -q '^PASS native setup URLs' "$work/check.log"
  grep -q '^PASS session command targets one GUI user' "$work/check.log"
  grep -q '^PASS 1944 native selection gates' "$work/check.log"
  grep -q '^PASS 8 structured provider states' "$work/check.log"
  grep -q '^PASS CH/A blocked ChatGPT' "$work/check.log"
  grep -q '^PASS 64 regional inputs' "$work/check.log"
  grep -q '^PASS read-only host window' "$work/check.log"
fi
mkdir -p dist
bash Lab/build-session.sh
python3 Lab/verification.py "$app"
archive="HarveySiriLab-0.2.0-beta.3-build.17-arm64.zip"
ditto -c -k --keepParent "$app" "$work/$archive"
ditto -x -k "$work/$archive" "$work/out"
copy="$work/out/Harvey Siri Lab.app"
codesign --verify --strict "$copy"
codesign --verify --strict "$copy/Contents/Helpers/MacLocationHelper"
diff -qr "$app" "$copy"
python3 Lab/verification.py "$copy"
if python3 -c 'import platform,sys; sys.exit(tuple(map(int,platform.mac_ver()[0].split(".")[:2])) < (27,3))'; then
  "$copy/Contents/MacOS/HarveySiriLab" --check > "$work/device-check.txt"
  grep -Fq '区码 通过 · 定位 通过' "$work/device-check.txt"
  echo "PASS packaged read-only check on macOS 27.3+"
else
  echo "SKIP packaged runtime on older host. No device validation."
fi
cp Lab/BetaNotes.txt Lab/CONNECT.md Lab/READ-ONLY.md Lab/WHY.md "$work/"
cd "$work"
shasum -a 256 "$bin" "$helper"
shasum -a 256 "$archive" BetaNotes.txt CONNECT.md READ-ONLY.md WHY.md | tee SHA256SUMS
shasum -a 256 -c SHA256SUMS
cp "$archive" BetaNotes.txt CONNECT.md READ-ONLY.md WHY.md SHA256SUMS "$dist/"
echo "PASS lab signature, arm64, deployment, archive and extracted copy"
