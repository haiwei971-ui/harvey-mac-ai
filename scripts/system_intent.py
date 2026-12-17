"""Look up and invoke the app in the Shortcuts editor on a disposable Mac."""
import platform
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
            if result.returncode:
                predicate = ('process == "linkd" AND (eventMessage CONTAINS[c] "teamId" '
                             'OR eventMessage CONTAINS[c] "harvey-mac-ai")')
                log = subprocess.run(["/usr/bin/log", "show", "--last", "60s", "--style", "compact",
                                      "--info", "--predicate", predicate],
                                     capture_output=True, text=True, timeout=25)
                for line in log.stdout.splitlines()[-80:]:
                    print("Intent diagnostic", line[:600])
            result.check_returncode()
            require("PASS Shortcuts action picker discovered Ask Local Model" in result.stdout,
                    "the test must run and find the action, skips will not be accepted")
            require("PASS added the action and edited the Question parameter" in result.stdout,
                    "the editor did not insert the action")
            if int(platform.mac_ver()[0].split(".")[0]) >= 27:
                require(not server.seen, "editing an action should not submit a query")
                print("PASS discovery and parameter editing only. Native runtime not tested on this ad hoc build.")
                return
            expected = ("/v1/chat/completions", None, {
                "model": "system-check", "stream": False,
                "messages": [{"role": "user", "content": "local test"}]})
            require(server.seen == [expected], f"unexpected requests from the system action: {server.seen}")
            print("PASS Shortcuts submitted exactly one isolated request to the correct model")
        finally:
            server.shutdown()
            thread.join()


if __name__ == "__main__":
    test()
