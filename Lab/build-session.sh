#!/bin/bash
# Native preference review. No third-party checkout, helper or service launcher.
set -euo pipefail
cd "$(dirname "$0")/.."
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
app="$work/Harvey Session.app"
dest="$PWD/dist/session"
bin="$app/Contents/MacOS/HarveySession"
mkdir -p "$app/Contents/"{MacOS,Resources} "$dest"
python3 - "$app/Contents/Info.plist" <<'PY'
import plistlib, sys
from pathlib import Path
info = plistlib.loads(Path("Lab/Info.plist").read_bytes())
if info["LSMinimumSystemVersion"] != "27.3" or info["CFBundleVersion"] != "18":
    raise ValueError("Wrong standalone deployment or version")
if not Path("Lab/SESSION.md").read_text().startswith("# Harvey Session · Beta 3 Build 18\n"):
    raise ValueError("Standalone guide does not match the build")
info.update(CFBundleIdentifier="io.github.haiwei971-ui.harvey-siri-session",
            CFBundleName="Harvey Session", CFBundleExecutable="HarveySession")
Path(sys.argv[1]).write_bytes(plistlib.dumps(info))
PY
xcrun swiftc -swift-version 5 -parse-as-library Lab/{Plan,Partner,NativeChoice,ChoiceCheck}.swift -o "$work/choices"
"$work/choices" | tee "$work/choices.log"
grep -q '^PASS 3456 standalone native-choice cases' "$work/choices.log"
xcrun swiftc -swift-version 5 -parse-as-library Lab/{Plan,Partner,NativeChoice,RestartReview,RestartCheck}.swift -o "$work/restart"
"$work/restart" | tee "$work/restart.log"
grep -q '^PASS 2304 restart report cases' "$work/restart.log"
xcrun swift Lab/Icon.swift "$work/HarveyLab.iconset"
iconutil -c icns "$work/HarveyLab.iconset" -o "$app/Contents/Resources/HarveyLab.icns"
xcrun swiftc -D SESSION_TRIAL -D NATIVE_SELECTION -swift-version 5 -target arm64-apple-macos27.3 \
    -O -whole-module-optimization -parse-as-library \
    Lab/{Plan,Partner,PartnerPreferences,Hardware,NativeSettings,NativeChoice,RestartReview,SessionTrial}.swift -o "$bin"
codesign --force --sign - --options runtime "$app"
codesign --verify --strict "$app"
lipo "$bin" -verify_arch arm64
xcrun vtool -show-build "$bin" | grep -Eq 'minos 27\.3$'
python3 - "$bin" <<'PY'
from pathlib import Path
import subprocess, sys
p = Path(sys.argv[1])
contents = p.parent.parent
expected = {"MacOS", "MacOS/HarveySession", "Resources", "Resources/HarveyLab.icns",
            "Info.plist", "_CodeSignature", "_CodeSignature/CodeResources"}
items = list(contents.rglob("*"))
if any(f.is_symlink() for f in items) or {str(f.relative_to(contents)) for f in items} != expected:
    raise ValueError("Unexpected item in the standalone application")
print("PASS standalone file allowlist, no helper, driver, startup item or alternate client")
payload = p.read_bytes()
if b"ExternalAIModel&view=setUpChatGPT" not in payload:
    raise ValueError("Missing ChatGPT setup destination")
for key in [b"BuiltInRegionSpoofRunner", b"BuiltInLocationRunner", b"MacLocationHelper", b"MacQwenBridgeHelper",
            b"com.apple.generativeexperiencesd", b"launchctl", b"csrutil", b"view=signIn", b"view=signOut",
            b"AuthorizationExecuteWithPrivileges", b"with administrator privileges", b"/usr/bin/osascript", b"api.openai.com"]:
    if key in payload:
        raise ValueError("Unexpected trial dependency " + str(key))
symbols = subprocess.check_output(["xcrun","nm","-u",str(p)], text=True)
if "_CFPreferencesSetValue" not in symbols or "_CFPreferencesSynchronize" not in symbols:
    raise ValueError("Missing reversible preference selection")
if any(x in symbols for x in ["_CFPreferencesSetMultiple", "_CFPreferencesSetAppValue", "_AuthorizationCreate"]):
    raise ValueError("Unexpected preference or authorization mechanism")
if any(x in symbols for x in ["NSTask", "ProcessC", "_posix_spawn", "_execve"]):
    raise ValueError("Process launcher linked into setup trial")
PY
archive="HarveySession-arm64.zip"
ditto -c -k --keepParent "$app" "$work/$archive"
ditto -x -k "$work/$archive" "$work/check"
codesign --verify --strict "$work/check/Harvey Session.app"
diff -qr "$app" "$work/check/Harvey Session.app"
cp "$work/$archive" Lab/SESSION.md "$dest/"
cd "$dest"
shasum -a 256 "$archive" SESSION.md | tee SHA256SUMS
shasum -a 256 -c SHA256SUMS
echo "PASS setup trial arm64, macOS 27.3 floor, archive, reviewed preference choice, no service launcher or vendor runner"
