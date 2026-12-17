"""Exercise a built macOS executable against disposable loopback servers only."""
import json
import subprocess
import sys
import threading
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

APP = Path("dist/Harvey Mac AI.app/Contents/MacOS/HarveyMacAI").resolve()
PROMPT = "请解释一个单元测试。".encode()
ANSWER = "这是本地测试。"


def require(condition, message):
    if not condition:
        raise RuntimeError(message)


class Stub(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def do_POST(self):
        body = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
        self.server.seen.append((self.path, self.headers.get("Authorization"), body))
        status = self.server.next_status
        if self.path == "/redirected":
            status = 500
        response = {"choices": [{"message": {"content": ANSWER}}]}
        data = json.dumps(response).encode() if status == 200 else b"private upstream error"
        self.send_response(status)
        if status == 307:
            self.send_header("Location", "/redirected")
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)


def invoke(backend, model="demo", text=PROMPT):
    return subprocess.run([str(APP), "--ask", backend, model], input=text,
                          capture_output=True, timeout=15, check=False)


def exercise(backend, port):
    with ThreadingHTTPServer(("127.0.0.1", port), Stub) as server:
        server.seen = []
        server.next_status = 200
        thread = threading.Thread(target=server.serve_forever, daemon=True)
        thread.start()
        try:
            reply = invoke(backend)
            require(reply.returncode == 0 and reply.stdout.decode().strip() == ANSWER,
                    f"{backend} could not return the fixture text: {reply.stderr!r}")
            expected = {"model": "demo", "stream": False,
                        "messages": [{"role": "user", "content": PROMPT.decode()}]}
            require(server.seen == [("/v1/chat/completions", None, expected)], "unexpected request")
            for code in [307, 500]:
                server.next_status = code
                previous = len(server.seen)
                failure = invoke(backend)
                require(failure.returncode != 0 and not failure.stdout, "unexpected success")
                require(b"private upstream error" not in failure.stderr, "raw error escaped")
                require(len(server.seen) == previous + 1, "redirect or retry detected")
            require(invoke(backend, text=b"   ").returncode != 0, "accepted empty input")
            require(len(server.seen) == 3, "unexpected extra request")
        finally:
            server.shutdown()
            thread.join()
    print(f"{backend} passed prompt, redirect, HTTP error and empty input checks")


if __name__ == "__main__":
    if not APP.is_file():
        sys.exit("Build the app first")
    require(invoke("remote").returncode == 64, "CLI remote route should be unavailable")
    exercise("ollama", 11434)
    exercise("lm-studio", 1234)
