#!/bin/bash
# CI only, when Xcode's project builder does not yet accept the requested minimum.
# Compile directly for 27.3. No deployment target substitution or binary patching.
set -euo pipefail
cd "$(dirname "$0")/.."
[[ "$GITHUB_ACTIONS" == true && "$RUNNER_ENVIRONMENT" == github-hosted ]]
target=arm64-apple-macos27.3
sdk="$(xcrun --sdk macosx --show-sdk-path)"
compiler="$(xcrun --find swiftc)"
toolchain="$(cd "$(dirname "$compiler")/../.." && pwd)"
work="$(mktemp -d "$RUNNER_TEMP/cross.XXXXXX")"
app="$PWD/dist/Harvey Mac AI.app"
contents="$app/Contents"
resources="$contents/Resources"
bin="$contents/MacOS/HarveyMacAI"
[[ ! -e "$app" ]]
mkdir -p "$contents/MacOS" "$resources"
cp Mac/Info.plist "$contents/Info.plist"
cp -R Mac/Resources/*.lproj "$resources/"
printf '%s\n' "$PWD"/Sources/HarveyMacAI/*.swift > "$work/sources"
printf '%s\n' '["AppIntent","AppShortcutsProvider","AppEntity","AppEnum","AppIntentsPackage","AppShortcut","AppShortcutPhrase","EntityQuery","AppIntentSnippet","AppIntentControlConfiguration"]' > "$work/protocols.json"
flags=(-sdk "$sdk" -target "$target" -O -whole-module-optimization -parse-as-library -swift-version 5)
xcrun swiftc "${flags[@]}" -module-name HarveyCore -emit-module -emit-module-path "$work/HarveyCore.swiftmodule" \
  -emit-object Sources/HarveyCore/*.swift -o "$work/core.o"
(
  cd "$work"
  xcrun swiftc "${flags[@]}" -module-name HarveyMacAI -I "$work" -emit-executable \
    -emit-const-values -Xfrontend -const-gather-protocols-file -Xfrontend "$work/protocols.json" \
    @"$work/sources" "$work/core.o" -o "$bin"
)
find "$work" "$contents/MacOS" -name '*.swiftconstvalues' > "$work/values"
cat "$work/values"
test -s "$work/values"
touch "$work/empty"
xcrun appintentsmetadataprocessor --toolchain-dir "$toolchain" --module-name HarveyMacAI \
  --sdk-root "$sdk" --xcode-version "$(xcodebuild -version | awk '/Build version/{print $3}')" \
  --platform-family macOS --deployment-target 27.3 --bundle-identifier io.github.haiwei971-ui.harvey-mac-ai \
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
codesign --force --sign - "$app"
codesign --verify --strict "$app"
python3 scripts/verify_intent.py "$app"
python3 scripts/check_deployment.py "$app"
