"""Check the packaged product. A successful Swift compile alone is insufficient."""
from pathlib import Path
import json
import subprocess
import sys

contents = Path(sys.argv[1]) / "Contents"
metadata = list(contents.rglob("Metadata.appintents/extract.actionsdata"))
if len(metadata) != 1 or b"AskLocalModelIntent" not in metadata[0].read_bytes():
    raise RuntimeError(f"Missing compiled AskLocalModelIntent, found {list(contents.rglob('*.actionsdata'))}")
for locale in ("en", "zh-Hans"):
    folder = contents / "Resources" / (locale + ".lproj")
    for name in ("Localizable.strings", "AppShortcuts.strings"):
        if not (folder / name).is_file():
            raise RuntimeError(f"Missing {locale} {name}")
    table = json.loads(subprocess.check_output(["plutil", "-convert", "json", "-o", "-",
                                                str(folder / "Localizable.strings")]))
    for key, translation in [("Ask Local Model", "询问本机模型"), ("Question", "问题"),
                             ("What would you like to ask?", "你想问什么？")]:
        if table.get(key) != (key if locale == "en" else translation):
            raise RuntimeError(f"Incorrect localization for {locale} {key}")
print("PASS compiled AskLocalModelIntent metadata and both localization bundles")

# Verify the final bundle, including the copy unpacked from the archive.
info = json.loads(subprocess.check_output(["plutil", "-convert", "json", "-o", "-",
                                           str(contents / "Info.plist")]))
actions = {"translate": "翻译", "polish": "润色", "summarize": "摘要"}
services = info.get("NSServices", [])
if len(services) != 3 or {s["NSUserData"] for s in services} != set(actions):
    raise RuntimeError("Unexpected text services")
executable = (contents / "MacOS" / info["CFBundleExecutable"]).read_bytes()
if b"processSelection:userData:error:" not in executable:
    raise RuntimeError("Missing Objective-C Services selector")
for entry in services:
    if (entry["NSMessage"] != "processSelection" or entry["NSPortName"] != info["CFBundleName"]
            or "public.utf8-plain-text" not in entry["NSSendTypes"]
            or "NSReturnTypes" in entry or "NSReturnFileTypes" in entry):
        raise RuntimeError("Services should receive plain text and never replace the selection")
for locale in ("en", "zh-Hans"):
    path = contents / "Resources" / (locale + ".lproj") / "ServicesMenu.strings"
    names = json.loads(subprocess.check_output(["plutil", "-convert", "json", "-o", "-", str(path)]))
    for entry in services:
        action = entry["NSUserData"]
        name = "Harvey Mac AI/" + action.capitalize()
        translated = name if locale == "en" else "Harvey Mac AI/" + actions[action]
        if entry["NSMenuItem"]["default"] != name or names.get(name) != translated:
            raise RuntimeError(f"Missing service label for {locale} {action}")
print("PASS three input-only Services, Objective-C selector, English and Chinese labels")
