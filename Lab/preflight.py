"""Offline checks. Exercise source and distribution guards without system changes."""
import plistlib
import platform
import re
import sys
import tempfile
from pathlib import Path
from prepare import checked, HERE, MANIFEST, prepare
from probe_check import check_probe


def expect_rejection(path, name):
    try:
        checked(path, name)
    except ValueError:
        return
    raise ValueError("Unsafe input accepted " + name)


def check(upstream):
    if platform.system() == "Darwin":
        check_probe()
    info = plistlib.loads((HERE / "Info.plist").read_bytes())
    if info["LSMinimumSystemVersion"] != "27.3" or info["CFBundleVersion"] != "14":
        raise ValueError("Mac target or build disagrees with Beta 3")
    workflow = (HERE.parent / ".github/workflows/siri-lab.yml").read_text()
    if "ref: " + MANIFEST["commit"] not in workflow or "repository: " + MANIFEST["repository"] not in workflow:
        raise ValueError("Pinned source differs from workflow")
    build = (HERE / "build.sh").read_text()
    archive = "HarveySiriLab-0.2.0-beta.3-build.14-arm64"
    plan = (HERE / "Plan.swift").read_text()
    if not all(check in text for check, text in [
        (archive + ".zip", build),
        ('static let display = "0.2.0 Beta 3"', plan),
        ('static let build = "14"', plan), ("Beta 3  ·  Build 14", (HERE / "BetaNotes.txt").read_text())
    ]):
        raise ValueError("Beta package, notes and application version must agree")
    if "Lab/GPT" in build or "appintentsmetadataprocessor" in build:
        raise ValueError("Unexpected alternate GPT integration in native build")
    production = next(l for l in build.splitlines() if l.startswith("files="))
    if any(x in production for x in ["Check", "Tests", "Fixture", "*"]):
        raise ValueError("Test-only code in binary build list")
    with tempfile.TemporaryDirectory() as tmp:
        root = Path(tmp).resolve()
        work = root / "generated"
        prepare(upstream, work)
        for name in MANIFEST["files"]:
            path = root / "changed" / name
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes((upstream / name).read_bytes() + b"!")
            expect_rejection(root / "changed", name)
            path.unlink()
            path.symlink_to(upstream / name)
            expect_rejection(root / "changed", name)
        print("PASS", len(MANIFEST["files"]) * 2, "source tamper / symlink cases")
        engine = (work / "Engine.swift").read_text()
        helper = (work / "LocationCore.swift").read_text()
        installer = (work / "enableMacosAI/install.sh").read_text()
        if any(s in engine for s in ("CFPreferencesSetValue", "BuiltInLocaleHelper", "killall", "/etc/hosts", "xattr -d")):
            raise ValueError("Unrelated locale or network changes")
        if "guard try store.readBytes() == original" not in helper:
            raise ValueError("No recovery read-back check")
        if re.search(r'(^|\s)nvram\s+(-d|[^\s]+=)|rm .*\$LEGACY_LOADER_DST', installer, re.M):
            raise ValueError("Boot arguments or existing files would be altered")
        for expected in ['if exitCode == 0 && log.contains("已移除 kext")', 'return .failed("未知恢复结果")']:
            if expected not in engine:
                raise ValueError("Missing result guard")
        print("PASS source revision, version, installer scope and result guards")


if __name__ == "__main__":
    check(Path(sys.argv[1]).resolve())
