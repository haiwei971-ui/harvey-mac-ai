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
files=(Lab/{Plan,Hardware,HarveyLab,LabView,NativeEditor,GPTClient,GPTShortcut,GPTIntents,GPTWindow,Operations}.swift "$prepared/Engine.swift" "$prepared/Pins.swift")
sdk="$(xcrun --sdk macosx --show-sdk-path)"
compiler="$(xcrun --find swiftc)"
toolchain="$(cd "$(dirname "$compiler")/../.." && pwd)"
resources="$contents/Resources"
cp -R Lab/Resources/*.lproj "$resources/"
for path in "${files[@]}"; do
  if [[ "$path" = /* ]]; then echo "$path"; else echo "$PWD/$path"; fi
done > "$work/sources"
flags+=(-sdk "$sdk" -parse-as-library)
printf '%s\n' '["AppIntent","AppShortcutsProvider","AppEntity","AppEnum","AppIntentsPackage","AppShortcut","AppShortcutPhrase","EntityQuery","AppIntentSnippet","AppIntentControlConfiguration"]' > "$work/protocols.json"
(
  cd "$work"
  xcrun swiftc "${flags[@]}" -module-name HarveySiriLab -I "$work" -emit-executable \
    -emit-const-values -Xfrontend -const-gather-protocols-file -Xfrontend "$work/protocols.json" \
    @"$work/sources" -o "$bin"
)
find "$work" "$contents/MacOS" -name '*.swiftconstvalues' > "$work/values"
cat "$work/values"
test -s "$work/values"
touch "$work/empty"
xcrun appintentsmetadataprocessor --toolchain-dir "$toolchain" --module-name HarveySiriLab \
  --sdk-root "$sdk" --xcode-version "$(xcodebuild -version | awk '/Build version/{print $3}')" \
  --platform-family macOS --deployment-target 27.3 --bundle-identifier io.github.haiwei971-ui.harvey-siri-lab \
  --output "$resources" --target-triple "$target" --binary-file "$bin" --force \
  --stringsdata-file "$work/shortcuts.stringsdata" --source-file-list "$work/sources" \
  --metadata-file-list "$work/empty" --static-metadata-file-list "$work/empty" \
  --swift-const-vals-list "$work/values" --compile-time-extraction --deployment-aware-processing
xcrun appshortcutstringsprocessor --source-file "$resources/en.lproj/AppShortcuts.strings" \
  --input-data-path "$resources/Metadata.appintents" --platform-family macOS --deployment-target 27.3 \
  --metadata-file-list "$work/empty"
for file in "$contents/MacOS/"*.swiftconstvalues; do
  if [[ -f "$file" ]]; then mv "$file" "$work/"; fi
done
for strings in "$resources/"*.lproj/*.strings; do plutil -convert binary1 "$strings"; done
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
  /usr/bin/shortcuts list --help 2>&1 | grep -- '--show-identifiers'
  /usr/bin/shortcuts run --help 2>&1 | grep -- '--output-type'
  cat > "$work/fixture-shortcuts" <<'END'
#!/bin/bash
set -eu
identifier=8418B60A-D7A0-4B29-9DF6-EDB1606E77E0
if [[ "$*" == "list --show-identifiers" ]]; then
    printf 'Harvey ChatGPT (%s)\n' "$identifier"
elif [[ "$#" == 4 && "$*" == "run $identifier --output-type public.utf8-plain-text" ]]; then
    echo invoked >> "$0.calls"
    printf 'fixture reply\n'
    /bin/cat
else
    exit 2
fi
END
  chmod 700 "$work/fixture-shortcuts"
  xcrun swiftc -D LAB_TEST -swift-version 5 -parse-as-library "${files[@]}" Lab/Check.swift Lab/GPTChecks.swift -o "$work/check"
  xcrun swiftc -swift-version 5 -parse-as-library "$prepared/LocationCore.swift" Lab/RecoveryCheck.swift -o "$work/recovery"
  "$work/recovery"
  ditto "$app" "$work/fixture.app"
  "$work/check" "$work/fixture.app" --window | tee "$work/check.log"
  grep -q "^PASS four Services preview only" "$work/check.log"
  grep -q "^PASS real AppIntent rejects unbound" "$work/check.log"
  grep -q "^PASS writing AppIntent rejects unbound" "$work/check.log"
  grep -q "^PASS selected text round-trip" "$work/check.log"
  test "$(cat "$work/fixture-shortcuts.calls")" = invoked
  grep -q '^PASS mainland 27.3 no writes' "$work/check.log"
  grep -q '^PASS read-only host window' "$work/check.log"
fi
mkdir -p dist
python3 Lab/verification.py "$app"
archive="HarveySiriLab-0.2.0-beta.3-arm64.zip"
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
cp Lab/BetaNotes.txt Lab/CONNECT.md "$work/"
cd "$work"
shasum -a 256 "$bin" "$helper"
shasum -a 256 "$archive" BetaNotes.txt CONNECT.md | tee SHA256SUMS
shasum -a 256 -c SHA256SUMS
cp "$archive" BetaNotes.txt CONNECT.md SHA256SUMS "$dist/"
echo "PASS lab signature, arm64, deployment, archive and extracted copy"
