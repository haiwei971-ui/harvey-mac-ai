#!/bin/bash
# One unprivileged arm64 trial. No third-party checkout, installation or system actions.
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
assert info["LSMinimumSystemVersion"] == "27.3"
info.update(CFBundleIdentifier="io.github.haiwei971-ui.harvey-siri-session",
            CFBundleName="Harvey Session", CFBundleExecutable="HarveySession")
Path(sys.argv[1]).write_bytes(plistlib.dumps(info))
PY
xcrun swift Lab/Icon.swift "$work/HarveyLab.iconset"
iconutil -c icns "$work/HarveyLab.iconset" -o "$app/Contents/Resources/HarveyLab.icns"
xcrun swiftc -D SESSION_TRIAL -swift-version 5 -target arm64-apple-macos27.3 \
    -O -whole-module-optimization -parse-as-library \
    Lab/{Plan,Partner,PartnerPreferences,Hardware,UserSession,SessionTrial}.swift -o "$bin"
codesign --force --sign - --options runtime "$app"
codesign --verify --strict "$app"
lipo "$bin" -verify_arch arm64
xcrun vtool -show-build "$bin" | grep -Eq 'minos 27\.3$'
python3 - "$bin" <<'PY'
from pathlib import Path
import subprocess, sys
p = Path(sys.argv[1])
payload = p.read_bytes()
# Swift can pack a short path into instruction immediates. The host suite
# checks the exact URL and argument list produced by UserSession.command.
if b"com.apple.generativeexperiencesd" not in payload:
    raise ValueError("Missing user session service in trial")
if not Path("Lab/UserSession.swift").read_text().count('URL(fileURLWithPath: "/bin/launchctl")') == 1:
    raise ValueError("Unexpected session executable")
for key in [b"BuiltInRegionSpoofRunner", b"BuiltInLocationRunner", b"MacLocationHelper", b"MacQwenBridgeHelper",
            b"AuthorizationExecuteWithPrivileges", b"with administrator privileges", b"/usr/bin/osascript", b"api.openai.com"]:
    if key in payload:
        raise ValueError("Unexpected trial dependency " + str(key))
symbols = subprocess.check_output(["xcrun","nm","-u",str(p)], text=True)
if "CFPreferencesSet" in symbols:
    raise ValueError("System preference writer linked into trial")
if not any(x in symbols for x in ["NSTask", "ProcessC"]):
    raise ValueError("Missing process launcher in trial")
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
echo "PASS session trial arm64, macOS 27.3 floor, archive, no vendor runner or system preference writer"
