# 查看 Siri 和创作的提供方记录

适用于 macOS 27.3 及以上版本。无需安装 Harvey。点代码框右上角的复制按钮，整段粘贴到「终端」后按回车。只需提供以「扩展记录」开头的一行。不要贴完整偏好、登录信息或屏幕截图。

```bash
/usr/bin/osascript -l JavaScript <<'HARVEY'
ObjC.import("Foundation")
function read(domain, key) {
    const d = $.NSUserDefaults.standardUserDefaults.persistentDomainForName("com.apple." + domain)
    if (!d || d.isNil()) return null
    const value = d.objectForKey(key)
    return value && !value.isNil() ? ObjC.deepUnwrap(value) : null
}
function flag(value, yes, no) {
    if (value === true || value === 1) return yes
    if (value === false || value === 0) return no
    return value == null ? "缺少标志" : "标志格式异常"
}
function entry(list, id) {
    if (list == null) return "未读到列表"
    if (typeof list !== "object" || Array.isArray(list)) return "列表格式异常"
    const item = list[id]
    if (item == null) return "没有记录"
    if (typeof item !== "object" || Array.isArray(item)) return "记录格式异常"
    return flag(item.unavailable, "标记不可用", "未标记不可用")
}
function run() {
    try {
        const domain = "generativepartnerservicesettings"
        const gpt = "com.apple.openai.chatgpt", qwen = "com.apple.external.snowflake"
        const list = read(domain, "AllLLMUISettings")
        const selected = read(domain, "selectedLLMId")
        const on = read("siri.generativeassistantsettings", "isEnabled")
        const name = selected === gpt ? "ChatGPT" : selected === qwen ? "千问" : "未知"
        return "扩展记录 · ChatGPT " + entry(list, gpt) + " · 千问 " + entry(list, qwen) +
            " · 偏好 " + name + " · Siri 助手标志 " + flag(on, "开", "关")
    } catch (_) {
        return "扩展记录 · 读取异常，未得出结论"
    }
}
HARVEY
```

这段命令只在本机读取当前用户的偏好。不会写入配置、启动 Siri、发送文本或联网，也不需要密码。记录字段是 macOS 的实现细节，可能随版本变化。此检查不能启用 ChatGPT。

旧版输出里的「开关」现称「Siri 助手标志」。它来自 `com.apple.siri.generativeassistantsettings` 的 `isEnabled`，不含提供方名称。已经得到结果的用户无需重跑。即使此项为开，偏好也是 ChatGPT，只要 ChatGPT 仍标记不可用，重复选择同一偏好就无法解除该标记。这个结果没有说明标记的原因。

| ChatGPT 一栏 | 含义 |
| --- | --- |
| 未读到列表、读取异常 | 没有得到列表，无法断定系统是否提供 ChatGPT |
| 没有记录 | 读到了列表，但其中没有已知的 ChatGPT 项 |
| 缺少标志、格式异常 | 现有数据不足以判断，不能当成允许切换 |
| 标记不可用 | 当前记录明确标记为不可用，不尝试修改提供方 |
| 未标记不可用 | 只说明这个标志为否，仍需看 Siri 设置和备忘录的实际入口 |

不必打开千问或更改系统保护。如果两个系统入口仍显示千问，本次原生接入未通过。
