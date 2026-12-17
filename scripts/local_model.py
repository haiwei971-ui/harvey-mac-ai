"""CI only. Exercise an isolated Ollama with a pinned non-Qwen model."""
import hashlib
import http.client
import json
import os
import platform
import re
import socket
import subprocess
import sys
import tempfile
import time
import urllib.request
from pathlib import Path

from intent_check import invoke_action, pin

VERSION = "0.40.23"
SHA256 = "db9a87f4340ab65a2231d728f15a44cb63532c6882994dc3bdb16469e53093ed"
URL = f"https://github.com/ollama/ollama/releases/download/v{VERSION}/ollama-darwin.tgz"
MODEL = "gemma3:1b"
MODEL_ID = "97558784bdc9175075a72655bf360b15da17df6b3b9e5182af9f8c0c8e58ba7c"
ADDRESS = ("127.0.0.1", 11434)
BASE = Path(os.getenv("RUNNER_TEMP", ".")) / "preview" if sys.argv[1:] == ["--preview"] else Path("dist")
APP = (BASE / "Harvey Mac AI.app/Contents/MacOS/HarveyMacAI").resolve()
PROMPT = "请用中文回答：苹果和香蕉都属于哪类食物？只用两个汉字回答。"
HTTP = urllib.request.build_opener(urllib.request.ProxyHandler({}))


def require(condition, detail):
    if not condition:
        raise RuntimeError(detail)


def api(method):
    url = f"http://127.0.0.1:11434/api/{method}"
    with HTTP.open(url, timeout=3) as response:
        return json.load(response)


def is_down():
    with socket.socket() as probe:
        probe.settimeout(1)
        return probe.connect_ex(ADDRESS) != 0


def ask():
    return subprocess.run([str(APP), "--ask", "ollama", MODEL], input=PROMPT.encode(),
                          capture_output=True, timeout=100, check=False)


def test(root):
    require(sys.argv[1:] in ([], ["--preview"], ["--core-only"]), "unexpected arguments")
    core = sys.argv[1:] == ["--core-only"]
    if core:
        probe = root / "gemma-core-probe"
        subprocess.run(["xcrun", "swiftc", *sorted(Path("Sources/HarveyCore").glob("*.swift")),
                        "scripts/GemmaProbe.swift", "-o", probe], check=True)
        print("Backend probe only. No app, device or Siri validation.", flush=True)
    else:
        require(tuple(map(int, platform.mac_ver()[0].split(".")[:2])) >= (27, 3), "requires macOS 27.3+")
        print("Testing executable SHA-256", hashlib.sha256(APP.read_bytes()).hexdigest(), flush=True)
    archive = root / "ollama.tgz"
    subprocess.run(["curl", "-fsSL", "--proto", "=https", "--proto-redir", "=https",
                    "--max-time", "240", "--retry", "2", "-o", str(archive), URL], check=True)
    require(hashlib.sha256(archive.read_bytes()).hexdigest() == SHA256, "Ollama checksum mismatch")
    subprocess.run(["tar", "-xzf", archive, "-C", root], check=True)
    binary = root / "ollama"
    require(binary.is_file(), "CLI absent from release")
    # Use a throwaway HOME and model directory. No user config, keys or cloud login.
    env = {"PATH": "/usr/bin:/bin:/usr/sbin:/sbin", "HOME": str(root),
           "OLLAMA_HOST": "127.0.0.1:11434", "OLLAMA_MODELS": str(root / "models"),
           "OLLAMA_NO_CLOUD": "1", "OLLAMA_NUM_PARALLEL": "1", "OLLAMA_CONTEXT_LENGTH": "2048"}
    require(is_down(), "another server already occupies port 11434")
    print(f"macOS {platform.mac_ver()[0]} {platform.machine()} | Ollama {VERSION} checksum OK", flush=True)
    with (root / "server.log").open("wb") as log:
        proc = subprocess.Popen([binary, "serve"], env=env, cwd=root, stdout=log, stderr=log)
        try:
            # Ollama can bind the socket while still discovering compute backends.
            deadline = time.monotonic() + 90
            while True:
                require(proc.poll() is None, "Ollama exited during startup")
                try:
                    version = api("version")["version"]
                    break
                except (OSError, http.client.HTTPException):
                    if time.monotonic() >= deadline:
                        raise
                    time.sleep(0.5)
            require(version == VERSION, "unexpected server version")
            print("Ollama HTTP API ready", flush=True)
            pull = subprocess.run([binary, "pull", MODEL], env=env, cwd=root, timeout=360,
                                  stdout=subprocess.DEVNULL, stderr=subprocess.PIPE)
            if pull.returncode:
                # Avoid logging signed blob URLs from registry failures.
                hint = re.findall(rb"(?:[0-9]{3} (?:Forbidden|Not Found|Unauthorized|Too Many Requests)|timeout|EOF|connection refused)", pull.stderr)
                raise RuntimeError(f"model pull failed with exit {pull.returncode}, signals {hint[-3:]}")
            digests = [m["digest"] for m in api("tags")["models"] if m["name"] == MODEL]
            require(len(digests) == 1, "missing local model")
            print(f"Local model {MODEL} digest {digests[0]}", flush=True)
            require(digests[0] == MODEL_ID, "unexpected model revision")
            if core:
                subprocess.run([probe], check=True, timeout=240)
                active = [m for m in api("ps")["models"] if m.get("digest") == digests[0]]
                require(len(active) == 1 and active[0]["details"]["family"] == "gemma3",
                        "loaded model family or digest mismatch")
                print("PASS Ollama resident model family and digest matched Gemma 3")
            else:
                started = time.monotonic()
                result = ask()
                elapsed = time.monotonic() - started
                require(result.returncode == 0, f"CLI failed: {result.stderr.decode()[:160]}")
                text = result.stdout.decode().strip()
                require(re.search(r"[\u4e00-\u9fff]", text), "no Chinese characters in answer")
                require("水果" in text, "missing expected Chinese term")
                require(any(m["digest"] == digests[0] and m["details"]["family"] == "gemma3"
                            for m in api("ps")["models"]), "model not resident")
                print(f"PASS local inference, Han text received, {elapsed:.2f}s, expected term present: {'水果' in text}")
                diagnostic = subprocess.run([str(APP), "--check", "ollama", MODEL],
                                            capture_output=True, timeout=100, check=False)
                require(diagnostic.returncode == 0 and b"han=yes" in diagnostic.stdout,
                        "local diagnostic did not confirm Han text")
                require(MODEL.encode() not in diagnostic.stdout and PROMPT.encode() not in diagnostic.stdout,
                        "diagnostic report exposed input")
                print("PASS built-in diagnostic against the loaded model")
                pin("ollama", MODEL)
                action = invoke_action(APP, PROMPT.encode())
                require(action.returncode == 0, f"intent failed: {action.stderr.decode()[:160]}")
                require(re.search(r"[\u4e00-\u9fff]", action.stdout.decode()), "no Han text in intent response")
                print("PASS AskLocalModelIntent.perform returned Han text from live Ollama")
        except Exception:
            # Only report known failure categories, never raw server logs.
            errors = (root / "server.log").read_text(errors="replace").lower()
            known = ("no metal", "metal device", "no compatible", "panic:", "failed to load",
                     "no such file", "out of memory", "forbidden", "not found", "timeout",
                     "llama runner", "signal: killed", "unsupported", "manifest", "unauthorized")
            print("Server diagnostics:", [x for x in known if x in errors], flush=True)
            raise
        finally:
            if proc.poll() is None:
                proc.terminate()
                try:
                    proc.wait(timeout=10)
                except subprocess.TimeoutExpired:
                    proc.kill()
                    proc.wait()
    require(is_down(), "Ollama still reachable")
    if core:
        subprocess.run([probe, "--down"], check=True, timeout=15)
        return
    failure = ask()
    require(failure.returncode == 1 and not failure.stdout and failure.stderr,
            "server-down test expected exit 1 and no answer")
    action = invoke_action(APP, PROMPT.encode())
    require(action.returncode == 1 and not action.stdout and action.stderr, "unexpected intent fallback")
    print("PASS CLI and intent after actual Ollama shutdown: exit 1, no answer")


if __name__ == "__main__":
    require(os.getenv("GITHUB_ACTIONS") == "true" and os.getenv("RUNNER_ENVIRONMENT") == "github-hosted",
            "Use an ephemeral GitHub-hosted runner")
    require(platform.system() == "Darwin" and platform.machine() == "arm64", "expected an arm64 Mac")
    with tempfile.TemporaryDirectory() as directory:
        test(Path(directory))
