"""Check the packaged beta and record the exact inputs. Offline, no installation."""
import json
import plistlib
import struct
import sys
from pathlib import Path
from prepare import HERE, MANIFEST, digest


def verify(app):
    c = app / "Contents"
    info = plistlib.loads((c / "Info.plist").read_bytes())
    if info["CFBundleIdentifier"] != "io.github.haiwei971-ui.harvey-siri-lab" or \
            info["CFBundleShortVersionString"] != "0.2.0" or info["CFBundleVersion"] != "12" or \
            info["LSMinimumSystemVersion"] != "27.3":
        raise ValueError("Wrong product, version or platform")
    for key in ("HarveySiriLab", "HarveyLab.icns"):
        if key not in info.values():
            raise ValueError("Missing " + key)
    # Third-party App Intents and Services must never impersonate the OS extension.
    if "NSServices" in info or "NSUserActivityTypes" in info or "INIntentsSupported" in info:
        raise ValueError("Unexpected alternate invocation")
    forbidden_names = {"Metadata.appintents", "AppShortcuts.strings", "ServicesMenu.strings", "extract.actionsdata"}
    if any(p.name in forbidden_names or p.suffix == ".appex" for p in c.rglob("*")):
        raise ValueError("Unexpected bundled action or service")
    executable = (c / "MacOS/HarveySiriLab").read_bytes()
    for marker in (b"AskHarveyGPT", b"WriteWithHarveyGPT", b"harveyWrite:userData:error:",
                   b"api.openai.com", b"/usr/bin/shortcuts", b"GPTWorkspace",
                   b"MacQwenBridgeHelper", b"prod-yabuli.qianwen.com"):
        if marker in executable:
            raise ValueError("Non-system integration found in the executable")
    print("PASS no alternate GPT client, App Intents or Services in package")
    icons = (c / "Resources/HarveyLab.icns").read_bytes()
    if icons[:4] != b"icns" or struct.unpack(">I", icons[4:8])[0] != len(icons):
        raise ValueError("Invalid icon")
    for p in app.rglob("*"):
        if p.is_symlink() or p.suffix in (".key", ".pem", ".p12", ".swift") or p.name in (
                ".env", ".git", "DesktopFixture", "LabTests", "HarveyMacAI", "MacQwenBridgeHelper"):
            raise ValueError("Unexpected package entry " + p.name)
    if json.loads((c / "Resources/upstream.json").read_text()) != MANIFEST:
        raise ValueError("Unexpected third-party inputs")
    for rel, expected in MANIFEST["files"].items():
        if rel.startswith("Vendor/") and not rel.endswith(("/install.sh", "/NOTICE.txt")):
            if digest((c / "Resources" / rel[7:]).read_bytes()) != expected:
                raise ValueError("Component mismatch " + rel)
    for f in ("MacOverseas-LICENSE", "enableMacosAI/LICENSE", "enableMacosAI/NOTICE.txt"):
        if not (c / "Resources" / f).is_file():
            raise ValueError("Missing " + f)
    print("PASS verified beta identity, icon, included notices, vendor bytes and file types")


if __name__ == "__main__":
    verify(Path(sys.argv[1]))
