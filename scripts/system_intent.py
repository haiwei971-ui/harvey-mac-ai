"""Check discovery and parameter editing in the Shortcuts editor on a disposable Mac."""
import subprocess
from pathlib import Path
import threading
import time
from http.server import ThreadingHTTPServer

from intent_check import pin
from smoke import Stub, ANSWER, require


def test():
    pin("lm-studio", "system-check")
    with ThreadingHTTPServer(("127.0.0.1", 1234), Stub) as server:
        server.seen = []
        server.next_status = 200
        server.answer = ANSWER
        thread = threading.Thread(target=server.serve_forever, daemon=True)
        thread.start()
        try:
            products = Path.home() / "Applications" / "HarveyPreview"
            args = ["xcodebuild", "-project", "Mac/HarveyMacAI.xcodeproj", "-configuration", "Release",
                    "CONFIGURATION_BUILD_DIR=" + str(products), "-scheme", "HarveyMenu",
                    "-destination", "platform=macOS,arch=arm64", "-derivedDataPath", ".build/system",
                    "-parallel-testing-enabled", "NO", "SWIFT_ACTIVE_COMPILATION_CONDITIONS=HARVEY_DISPOSABLE_MAC"]
            subprocess.run(args + ["build-for-testing"], check=True, timeout=300)
            app = products / "Harvey Mac AI.app"
            subprocess.run(["open", str(app)], check=True)
            time.sleep(4)
            subprocess.run(["pgrep", "-x", "HarveyMacAI"], check=True)
            result = subprocess.run(args + ["test-without-building",
                                    "-only-testing:HarveyUITests/ShortcutTests/testActionInShortcuts"],
                                    stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, timeout=120)
            print(result.stdout)
            result.check_returncode()
            require("PASS Shortcuts action picker discovered Ask Local Model" in result.stdout,
                    "the test must run and find the action, skips will not be accepted")
            require("PASS added the action and edited the Question parameter" in result.stdout,
                    "the editor did not insert the action")
            require(not server.seen, "editing an action should not submit a query")
            print("PASS discovery and editing only. The ad hoc build lacks a signing team for native execution.")
        finally:
            server.shutdown()
            thread.join()


if __name__ == "__main__":
    test()
