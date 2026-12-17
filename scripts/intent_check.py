"""Exercise perform() inside the actual app. Disposable hosted Macs only."""
import json
import os
import subprocess
import threading
import time
from pathlib import Path
from http.server import ThreadingHTTPServer

from smoke import APP, ANSWER, PROMPT, Stub, require

DOMAIN = "io.github.haiwei971-ui.harvey-mac-ai"


def configure(name, value):
    require(os.getenv("GITHUB_ACTIONS") == "true" and os.getenv("RUNNER_ENVIRONMENT") == "github-hosted",
            "Use an ephemeral GitHub-hosted runner")
    subprocess.run(["defaults", "write", DOMAIN, name, "-string", value], check=True)


def pin(backend, model):
    configure("shortcut.target", json.dumps({"backend": backend, "name": model}))


def invoke_action(app=APP, question=PROMPT):
    return subprocess.run([str(app), "--shortcut"], input=question, capture_output=True, timeout=35)


def expect_error(result, message):
    require(result.returncode == 1 and not result.stdout, "action should fail without returning text")
    require(message in result.stderr.decode(), f"unexpected intent failure: {result.stderr!r}")


class IntentStub(Stub):
    def do_POST(self):
        if self.server.stall:
            self.server.stalled.set()
            self.server.finish.wait(32)
        else:
            super().do_POST()


def cancel_pending_request(server):
    probe = Path(os.environ["RUNNER_TEMP"]) / "harvey-cancel-check"
    with subprocess.Popen([probe], stdin=subprocess.PIPE) as process:
        try:
            require(server.stalled.wait(8), "request did not reach fixture before cancellation")
            process.communicate(input=bytes([1]), timeout=5)
            require(process.returncode == 0, "pending request did not cancel cleanly")
        finally:
            if process.poll() is None:
                process.kill()
    server.stalled.clear()


def exercise():
    configure("shortcut.target", "")
    expect_error(invoke_action(), "Set for Siri")
    configure("remote.base", "https://example.invalid/v1")
    configure("remote.model", "unrelated-remote")
    configure("studio.model", "unrelated-studio")
    pin("remote", "remote")
    expect_error(invoke_action(), "Set for Siri")
    pin("ollama", "invalid:cloud")
    expect_error(invoke_action(), "downloaded")
    pin("lm-studio", "pinned-model")
    with ThreadingHTTPServer(("127.0.0.1", 1234), IntentStub) as server:
        server.answer = ANSWER
        server.seen = []
        server.next_status = 200
        server.stall = False
        server.stalled = threading.Event()
        server.finish = threading.Event()
        thread = threading.Thread(target=server.serve_forever, daemon=True)
        thread.start()
        try:
            expected = []
            for question in [PROMPT, "第二个问题。".encode()]:
                reply = invoke_action(question=question)
                require(reply.returncode == 0 and reply.stdout.decode().strip() == ANSWER,
                        f"unexpected intent result: {reply.stderr!r}")
                expected.append(("/v1/chat/completions", None, {
                    "model": "pinned-model", "stream": False,
                    "messages": [{"role": "user", "content": question.decode()}]}))
                require(server.seen == expected, "wrong route, authorization, history or retry")
            expect_error(invoke_action(question=b"  "), "65,536")
            require(len(server.seen) == 2, "submitted empty question")
            for status, reason in [(307, "Redirect"), (503, "HTTP 503")]:
                server.next_status = status
                failure = invoke_action()
                expect_error(failure, reason)
                require(b"private upstream" not in failure.stderr, "upstream details leaked")
            require(len(server.seen) == 4, "unexpected retry or redirect")
            print("PASS direct App Intent, fresh processes, pinned LM Studio fixture, one turn, no key")
            server.stall = True
            cancel_pending_request(server)
            start = time.monotonic()
            expect_error(invoke_action(), "timed out")
            elapsed = time.monotonic() - start
            require(server.stalled.is_set() and 18 < elapsed < 32, "unexpected timeout duration")
            print(f"PASS stalled App Intent timed out in {elapsed:.1f}s")
        finally:
            server.finish.set()
            server.shutdown()
            thread.join()
    expect_error(invoke_action(), "model server")
    configure("shortcut.target", "")
    expect_error(invoke_action(), "Set for Siri")
    print("PASS invalid pins, empty input, redirection, error privacy, server down and unlink")


if __name__ == "__main__":
    exercise()
