"""Check the packaged product. A successful Swift compile alone is insufficient."""
from pathlib import Path
import plistlib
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
print("PASS compiled AskLocalModelIntent metadata and both localization bundles")
