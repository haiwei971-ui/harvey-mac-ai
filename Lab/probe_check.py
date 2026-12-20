"""Exercise the exact copyable command and synthetic preferences, without writing defaults."""
import json
import subprocess
from pathlib import Path


def check_probe():
    doc = Path(__file__).with_name("READ-ONLY.md").read_text()
    shell = doc.split("```bash\n", 1)[1].split("\n```", 1)[0] + "\n"
    start = "/usr/bin/osascript -l JavaScript <<'HARVEY'\n"
    if not shell.startswith(start) or not shell.endswith("\nHARVEY\n"):
        raise ValueError("Unexpected probe format")
    js = shell[len(start):-len("HARVEY\n")]
    if "HARVEY" in js or "setObject" in js or "Application(" in js or "doShellScript" in js:
        raise ValueError("Unexpected scripting action")

    def evaluate(command):
        proc = subprocess.run(["/bin/zsh", "-f"], input=command, capture_output=True, text=True, timeout=15)
        # Never echo raw preferences or interpreter output to public logs.
        if proc.returncode or len(proc.stdout.strip().splitlines()) != 1:
            raise ValueError("Probe did not produce one status line")
        return proc.stdout.strip()

    line = evaluate(shell)
    if not line.startswith("扩展记录 · ChatGPT ") or len(line) > 100:
        raise ValueError("Native read did not produce a classified response")

    gpt = "com.apple.openai.chatgpt"
    qwen = "com.apple.external.snowflake"
    cases = [
        ({}, "未读到列表"), ({"AllLLMUISettings": []}, "列表格式异常"),
        ({"AllLLMUISettings": {qwen: {"unavailable": False}}}, "没有记录"),
        ({"AllLLMUISettings": {gpt: "private-value"}}, "记录格式异常"),
        ({"AllLLMUISettings": {gpt: {"enablementCount": 1}}}, "缺少标志"),
        ({"AllLLMUISettings": {gpt: {"unavailable": "0"}}}, "标志格式异常"),
        ({"AllLLMUISettings": {gpt: {"unavailable": True}}}, "标记不可用"),
        ({"AllLLMUISettings": {gpt: {"unavailable": 0}}}, "未标记不可用"),
    ]
    # Exercise the ObjC bridge using Foundation dictionaries, without setting real preferences.
    def simulate(entries, assistant):
        domains = {"generativepartnerservicesettings": entries, "siri.generativeassistantsettings": assistant}
        encoded = json.dumps(json.dumps(domains))
        source = f"$.NSJSONSerialization.JSONObjectWithDataOptionsError($({encoded}).dataUsingEncoding($.NSUTF8StringEncoding), 0, null).objectForKey(domain)"
        fake = shell.replace('$.NSUserDefaults.standardUserDefaults.persistentDomainForName("com.apple." + domain)', source)
        if fake == shell:
            raise ValueError("Fixture cannot replace preference reader")
        return evaluate(fake)

    for entries, label in cases:
        entries.update(selectedLLMId="private-value")
        out = simulate(entries, {"isEnabled": False})
        if not out.startswith("扩展记录 · ChatGPT " + label + " · 千问 ") or not out.endswith("偏好 未知 · Siri 助手标志 关") or "private-value" in out:
            raise ValueError("Unexpected provider classification for " + label)
    conflict = {"selectedLLMId": gpt, "isEnabled": False, "AllLLMUISettings": {
        gpt: {"unavailable": True}, qwen: {"unavailable": False}
    }}
    out = simulate(conflict, {"isEnabled": True})
    if out != "扩展记录 · ChatGPT 标记不可用 · 千问 未标记不可用 · 偏好 ChatGPT · Siri 助手标志 开":
        raise ValueError("Assistant and partner domains must remain independent")
    print("PASS read-only macOS probe, 8 structured preference samples and independent assistant flag")


if __name__ == "__main__":
    check_probe()
