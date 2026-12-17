"""Ask through Apple's out-of-process App Intents testing framework on a disposable Mac."""
import subprocess
import threading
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
            subprocess.run(["xcodebuild", "test", "-project", "Mac/HarveyMacAI.xcodeproj",
                            "-scheme", "HarveyMenu", "-destination", "platform=macOS,arch=arm64",
                            "-derivedDataPath", ".build/system", "-parallel-testing-enabled", "NO",
                            "-only-testing:HarveyUITests/ShortcutTests/testDiscoverAndAskAfterRelaunch"],
                           check=True, timeout=360)
            expected = [("/v1/chat/completions", None, {
                "model": "system-check", "stream": False,
                "messages": [{"role": "user", "content": question}]
            }) for question in ["第一问", "第二问"]]
            require(server.seen == expected, "expected two isolated requests from the system action")
            print("PASS system intent discovery, execution and relaunch with exact request bodies")
        finally:
            server.shutdown()
            thread.join()


if __name__ == "__main__":
    test()
