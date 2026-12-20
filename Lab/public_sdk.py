"""Review public macOS SDK names only. A text search is not a capability verdict."""
from collections import defaultdict
from pathlib import Path
import re
import subprocess


def sdk_value(flag):
    return subprocess.check_output(["xcrun", "--sdk", "macosx", flag], text=True, timeout=20).strip()


# Look for provider-specific names and generic provider-selection names.
# This search cannot follow types across declarations or identify arbitrary APIs.
controls = {"AppKit": "NSWritingToolsCoordinator", "AppIntents": "AppIntent",
            "FoundationModels": "SystemLanguageModel"}
terms = re.compile(r"chatgpt|qwen|generativepartner|intelligenceextension|siriextension|"
                   r"llmprovider|modelprovider|writingtools|writingassistant")
names = re.compile(r"\b[A-Za-z][A-Za-z0-9_]*\b")
comments = re.compile(r"/\*.*?\*/|//[^\n]*", re.S)


def public_files(framework):
    yield from (framework / "Headers").rglob("*.h")
    for folder in (framework / "Modules").glob("*.swiftmodule"):
        for arch in ["arm64e", "arm64", "x86_64"]:
            interface = folder / (arch + "-apple-macos.swiftinterface")
            if interface.is_file():
                yield interface
                break


def inspect(root, version):
    found = defaultdict(set)
    seen = set()
    files = 0
    frameworks = set()
    for framework in sorted(root.glob("*.framework")):
        name = framework.stem
        for path in public_files(framework):
            text = comments.sub(" ", path.read_text(encoding="utf-8", errors="replace"))
            if name in controls and re.search(r"\b" + controls[name] + r"\b", text):
                seen.add(name)
            if terms.search(text.lower()):
                found[name].update(t for t in names.findall(text) if terms.search(t.lower()))
            files += 1
            frameworks.add(name)
    missing = sorted(controls.keys() - seen)
    if missing:
        raise RuntimeError("SDK sample incomplete, missing positive controls in " + ", ".join(missing))
    print(f"Public SDK {version}: {len(frameworks)} frameworks, {files} header/interface files")
    for name in sorted(found):
        hits = sorted(found[name])
        candidates = [s for s in hits if "writingtools" not in s.lower()
                      or re.search(r"provider|model|compos|select|extension|chatgpt", s, re.I)]
        print(f"Public SDK {name}: {len(hits)} related names, candidates " + (", ".join(candidates) or "none"))
    print("Public SDK named ChatGPT/Qwen references:", sum(
        bool(re.search("chatgpt|qwen", token, re.I)) for group in found.values() for token in group))
    print("PASS public SDK controls: " + ", ".join(controls.values()) + ". Names alone cannot establish device support.")
    return found


if __name__ == "__main__":
    inspect(Path(sdk_value("--show-sdk-path")) / "System/Library/Frameworks", sdk_value("--show-sdk-version"))
