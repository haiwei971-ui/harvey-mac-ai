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
            info["CFBundleShortVersionString"] != "0.2.0" or info["CFBundleVersion"] != "9" or \
            info["LSMinimumSystemVersion"] != "27.3":
        raise ValueError("Wrong product, version or platform")
    for key in ("HarveySiriLab", "HarveyLab.icns"):
        if key not in info.values():
            raise ValueError("Missing " + key)
    resources = c / "Resources"
    services = info.get("NSServices", [])
    if len(services) != 4 or {s["NSUserData"] for s in services} != {"ask", "draft", "polish", "summary"}:
        raise ValueError("Incomplete Services menu")
    for item in services:
        if (item["NSMessage"] != "harveyWrite" or item["NSPortName"] != info["CFBundleName"]
                or "public.utf8-plain-text" not in item["NSSendTypes"] or "NSReturnTypes" in item):
            raise ValueError("Not an input-only text service")
    if b"harveyWrite:userData:error:" not in (c/"MacOS/HarveySiriLab").read_bytes():
        raise ValueError("Missing service handler")
    metadata = json.loads((resources / "Metadata.appintents/extract.actionsdata").read_bytes())
    phrases = set()
    for identifier, parameters, trigger in [
        ("AskHarveyGPT", {"question"}, "Ask ${applicationName}"),
        ("WriteWithHarveyGPT", {"operation", "sourceText"}, "Write with ${applicationName}")
    ]:
        intent = metadata["actions"].get(identifier, {})
        if (not intent.get("isDiscoverable") or not intent.get("isAuthPolExplicit")
                or not intent.get("outputType") or {p["name"] for p in intent.get("parameters", [])} != parameters):
            raise ValueError("Missing parameters, output or authentication for " + identifier)
        for_action = {phrase["key"] for item in metadata["autoShortcuts"]
                      if item["actionIdentifier"] == identifier for phrase in item["phraseTemplates"]}
        if for_action != {trigger}:
            raise ValueError("No Siri invocation phrase for " + identifier)
        phrases.add(trigger)
    for language in ("en", "zh-Hans"):
        folder = resources / (language + ".lproj")
        labels = plistlib.loads((folder/"ServicesMenu.strings").read_bytes())
        if set(labels) != {s["NSMenuItem"]["default"] for s in services}:
            raise ValueError("Incomplete service labels")
        shortcuts = plistlib.loads((folder / "AppShortcuts.strings").read_bytes())
        localized = plistlib.loads((folder / "Localizable.strings").read_bytes())
        required = {"Ask Harvey GPT", "Question", "What would you like to ask?",
                    "Write with Harvey GPT", "Source text", "Writing task", "What text should I work on?"}
        if not phrases <= set(shortcuts) or not required <= set(localized):
            raise ValueError("Incomplete localized shortcut")
    print("PASS AskHarveyGPT and WriteWithHarveyGPT metadata, four input-only Services and two languages")
    icons = (c / "Resources/HarveyLab.icns").read_bytes()
    if icons[:4] != b"icns" or struct.unpack(">I", icons[4:8])[0] != len(icons):
        raise ValueError("Invalid icon")
    for p in app.rglob("*"):
        if p.is_symlink() or p.suffix in (".key", ".pem", ".p12", ".swift") or p.name in (
                ".env", ".git", "DesktopFixture", "LabTests", "HarveyMacAI"):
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
