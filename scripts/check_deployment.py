"""Fail if the Swift package, Xcode app, package metadata or executable disagree."""
import plistlib
import re
import subprocess
import sys
from pathlib import Path

contents = Path(sys.argv[1]) / "Contents"
minimum = "27.3"
plist = plistlib.loads((contents / "Info.plist").read_bytes())
if plist["LSMinimumSystemVersion"] != minimum:
    raise SystemExit("Incorrect LSMinimumSystemVersion")
if '.macOS("27.3")' not in Path("Package.swift").read_text():
    raise SystemExit("Swift package platform mismatch")
project = Path("Mac/HarveyMacAI.xcodeproj/project.pbxproj").read_text()
targets = re.findall(r"MACOSX_DEPLOYMENT_TARGET = ([^;]+);", project)
if not targets or set(targets) != {minimum}:
    raise SystemExit("Xcode deployment targets disagree")
binary = contents / "MacOS" / plist["CFBundleExecutable"]
build = subprocess.check_output(["xcrun", "vtool", "-show-build", str(binary)], text=True)
print(build)
versions = re.findall(r"^\s*minos\s+(\S+)", build, re.M)
if not versions or set(versions) != {minimum}:
    raise SystemExit(f"Unexpected Mach-O deployment target {versions}")
print("PASS macOS 27.3 minimum in SwiftPM, Xcode, Info.plist and Mach-O")
