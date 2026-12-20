"""Exercise the exact copyable command and synthetic preferences, without writing defaults."""
import json
import plistlib
import tempfile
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


    # Exercise the same osascript reader against binary plists in a disposable directory.
    policy_doc = Path(__file__).with_name("WHY.md").read_text()
    command = policy_doc.split("```bash\n", 1)[1].split("\n```", 1)[0] + "\n"
    if not command.startswith("/usr/bin/osascript -l JavaScript <<'LAB'\n") or not command.endswith("\nLAB\n"):
        raise ValueError("Unexpected regional reader format")
    if command.count("/private/var/db/") != 1 or any(x in command for x in [
        "Application(", "doShellScript", "writeTo", "setObject", "https:", "NSUserDefaults"
    ]):
        raise ValueError("Unexpected regional reader behavior")
    if not evaluate(command).startswith("资格线索 · "):
        raise ValueError("Unclassified host result")
    with tempfile.TemporaryDirectory() as tmp:
        fixture = command.replace("/private/var/db/", tmp + "/")
        first = Path(tmp) / "eligibilityd" / "eligibility.plist"
        second = Path(tmp) / "os_eligibility" / "eligibility.plist"
        for target in (first, second):
            target.parent.mkdir()
        if evaluate(fixture) != "资格线索 · 未读到可识别的记录":
            raise ValueError("Missing files misclassified")

        def domain(answer, **inputs):
            return {"os_eligibility_answer_t": answer,
                    "status": {"OS_ELIGIBILITY_INPUT_" + k: v for k, v in inputs.items()}}

        def write(path, **domains):
            path.write_bytes(plistlib.dumps({"OS_ELIGIBILITY_DOMAIN_" + k: v for k, v in domains.items()},
                                          fmt=plistlib.FMT_BINARY))

        write(first, BEMBIDION=domain(4, DEVICE_REGION_CODE=3, UNKNOWN="never-export-this"))
        if evaluate(fixture) != "资格线索 · 存在大陆策略信号 · 地区策略输入 设备销售区 · 语言未确认":
            raise ValueError("Missing core masked regional input")
        write(second, GREYMATTER=domain(4, DEVICE_AND_SIRI_LANGUAGE_MATCH=2),
              FOUNDATION_MODELS=domain(2, COUNTRY_BILLING=2, COUNTRY_LOCATION=2))
        if evaluate(fixture) != "资格线索 · 仅设备端模型有地区限制线索 · 设备端模型输入 账单地区、所在地 · 语言不匹配":
            raise ValueError("Mixed snapshots or misidentified provider")
        write(first, GREYMATTER=domain(4, DEVICE_LANGUAGE=3, SIRI_LANGUAGE=3, DEVICE_AND_SIRI_LANGUAGE_MATCH=3),
              BEMBIDION=domain("4", DEVICE_REGION_CODE=3), AI_LABELING=domain(False))
        if evaluate(fixture) != "资格线索 · 大陆策略未确认 · 未确认具体地区因素 · 语言匹配":
            raise ValueError("Malformed policy data misclassified")
        write(first, GREYMATTER=domain(4), AI_LABELING=domain(4),
              FOUNDATION_MODELS=domain(2, DEVICE_REGION_CODE=2))
        if evaluate(fixture) != "资格线索 · 存在大陆策略信号 · 设备端模型输入 设备销售区 · 语言未确认":
            raise ValueError("Model-only input incorrectly attributed to regional policy")
        write(first, GREYMATTER=domain(4), BEMBIDION=domain(4, DEVICE_REGION_CODE=3),
              FOUNDATION_MODELS=domain(2, DEVICE_REGION_CODE=2, COUNTRY_BILLING=2))
        if evaluate(fixture) != "资格线索 · 存在大陆策略信号 · 地区策略输入 设备销售区 · 设备端模型输入 设备销售区、账单地区 · 语言未确认":
            raise ValueError("Independent regional evidence was merged")
        print("PASS read-only regional probe, 6 binary plist and fallback cases")

if __name__ == "__main__":
    check_probe()
