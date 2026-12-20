"""Exercise Finder on the isolated CI desktop with an ephemeral UI test target."""
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import sys
import json

if os.environ.get("RUNNER_ENVIRONMENT") != "github-hosted" or os.environ.get("GITHUB_ACTIONS") != "true":
    raise SystemExit("Only run on a disposable GitHub desktop")

lab = sys.argv[1:] == ["--lab"]
work = Path(tempfile.mkdtemp(prefix="drag-", dir=os.environ["RUNNER_TEMP"]))
mac = work / "Mac"
project = mac / "HarveyMacAI.xcodeproj"
# Copy only the build layout. This host has its own entry point, name, ID,
# Info.plist, tests and deployment version. Never change the product target.
shutil.copytree("Mac/HarveyMacAI.xcodeproj", project)
host = subprocess.check_output(["sw_vers", "-productVersion"], text=True).strip().split(".")[0] + ".0"
pbx = project / "project.pbxproj"
scheme = project / "xcshareddata/xcschemes/HarveyMenu.xcscheme"
for path in [pbx, scheme]:
    path.write_text(path.read_text().replace("Harvey Mac AI.app", "DragFixture.app")
                    .replace("27.3;", host + ";")
                    .replace("io.github.haiwei971-ui.harvey-mac-ai.uitests", "org.example.dragfixture.uitests"))
(mac / "App.xcconfig").write_text("""PRODUCT_NAME = DragFixture
PRODUCT_BUNDLE_IDENTIFIER = org.example.dragfixture
GENERATE_INFOPLIST_FILE = YES
CODE_SIGN_IDENTITY = -
CODE_SIGN_STYLE = Manual
SWIFT_ACTIVE_COMPILATION_CONDITIONS = $(inherited) HARVEY_UI_FIXTURE
""")
(mac / "UITests").mkdir()
(mac / "Resources").mkdir()
shutil.copyfile("scripts/DragTests.swift", mac / "UITests/DragTests.swift")
(work / "Package.swift").write_text(f"""// swift-tools-version: 5.9
import PackageDescription
let package = Package(name: "DragProbe", platforms: [.macOS("{host}")],
    products: [.library(name: "HarveyCore", targets: ["HarveyCore"])],
    targets: [.target(name: "HarveyCore")])
""")
shutil.copytree("Sources/HarveyCore", work / "Sources/HarveyCore")
ui = work / "Sources/HarveyMacAI"
if lab:
    ui.mkdir()
    for name in ["HarveyLab", "Plan", "Partner", "LabView", "NativeEditor", "NativeSettings", "NativeChoice", "RestartReview", "DesktopFixture", "UserSession", "SessionTrial"]:
        shutil.copyfile(f"Lab/{name}.swift", ui / f"{name}.swift")
    shutil.copyfile("Lab/DesktopTests.swift", mac / "UITests/LabUITests.swift")
else:
    shutil.copytree("Sources/HarveyMacAI", ui, ignore=shutil.ignore_patterns("Launcher.swift"))
    (ui / "Fixture.swift").write_text("""import AppKit
    @main enum Fixture {
        @MainActor static func main() {
            guard Bundle.main.bundleIdentifier == "org.example.dragfixture" else { exit(64) }
            DesktopApplication.run()
        }
    }
    """)
args = ["xcodebuild", "-project", str(project), "-scheme", "HarveyMenu", "-configuration", "Debug",
        "-destination", "platform=macOS,arch=arm64", "-derivedDataPath", str(work / "build"),
        "-parallel-testing-enabled", "NO", "-only-testing:HarveyUITests/DragTests/testDragAfterClose", "test"]
if lab:
    result = work / "Lab.xcresult"
    args[-1:-1] = ["-resultBundlePath", str(result), "-only-testing:HarveyUITests/LabUITests/testConsentAndWindow",
                   "-only-testing:HarveyUITests/LabUITests/testStaleSession",
                   "-only-testing:HarveyUITests/LabUITests/testNativePreference",
                   "-only-testing:HarveyUITests/LabUITests/testMainlandReadOnly",
                   "-only-testing:HarveyUITests/LabUITests/testSetupWindow",
                   "-only-testing:HarveyUITests/LabUITests/testChoiceReview",
                   "-only-testing:HarveyUITests/LabUITests/testRestartReview",
                   "-only-testing:HarveyUITests/LabUITests/testSettingsNavigation"]
test = subprocess.run(args, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, timeout=400 if lab else 300)
if lab:
    attachments = work / "attachments"
    saved = Path("dist/screens")
    saved.mkdir(parents=True, exist_ok=True)
    subprocess.run(["xcrun", "xcresulttool", "export", "attachments", "--path", str(result),
                    "--output-path", str(attachments)], check=False, timeout=45)
    manifest = attachments / "manifest.json"
    if manifest.is_file():
        for suite in json.loads(manifest.read_text()):
            for entry in suite.get("attachments", []):
                for name in ("start", "review", "acceptance", "mainland",
                             "finderAfterClose", "finderAfterQuit"):
                    if entry.get("suggestedHumanReadableName", "").startswith("HarveyLab-" + name):
                        source = attachments / Path(entry["exportedFileName"]).name
                        if source.read_bytes().startswith(bytes.fromhex("89504e470d0a1a0a")):
                            shutil.copyfile(source, saved / (name + ".png"))
for line in test.stdout.splitlines():
    if any(x in line for x in ("error:", "PASS ", "Finder fixture", "DropHere", "AfterClose.txt", "AfterQuit.txt")):
        print(line[:500])
if test.returncode:
    print(test.stdout[-6800:])
    test.check_returncode()
for marker in ("PASS dragged the main window", "PASS Finder moved a temporary file AfterClose",
               "PASS Finder moved a temporary file AfterQuit"):
    if marker not in test.stdout:
        raise SystemExit("Missing " + marker)
if lab:
    for marker in ("PASS cancel did not carry consent", "PASS busy close keeps progress visible",
                   "PASS fixture actually checked both responses before close",
                   "PASS actual close and Command-1 reopen", "PASS mainland read-only diagnosis",
                   "PASS Compose with Qwen", "PASS system editor and no alternate entry points",
                   "PASS stale user session requires confirmation", "PASS native preference fixture",
                   "PASS CH/A Qwen conflict suppresses setup", "PASS settings navigation observation", "PASS standalone setup window",
                   "PASS standalone choice and restore", "PASS simulated new boot", "Executed 9 tests, with 0 failures"):
        if marker not in test.stdout:
            print(test.stdout[-2200:])
            raise SystemExit("Missing " + marker)
