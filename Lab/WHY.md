# 两个系统入口只有千问，ChatGPT 记录不可用

适用于国行 Mac，macOS 27.3 及以上。已经看到「偏好 ChatGPT」和「ChatGPT 标记不可用」时，重复切换偏好没有意义。下列检查只看系统有没有报告具体的限制线索，不再读提供方偏好。

## 先判断有没有可用的官方入口

1. 核对[服务地区列表](https://help.openai.com/en/articles/7947663-chatgpt-supported-countries)。Apple 要求 ChatGPT App 和服务在当地均可用。若所在地不受支持，本地设置无法提供服务资格。
2. 在「系统设置 → 屏幕时间 → 内容与隐私 → 智能与 Siri」查看智能扩展和写作工具。若受管理，请与管理员核对。若使用个人设置，可以在本人允许的范围内恢复对应权限。
3. 在「通用 → 语言与地区」和 Siri 设置核对两者使用同一种受支持语言。若刚切换过语言，等资源完成下载。英语也适用于千问。
4. 如 Siri 里有「设置扩展」，先展开列表。有 ChatGPT 时，按 [Apple 说明](https://support.apple.com/guide/mac-help/turn-on-chatgpt-mchlfc5cf131/mac)启用并分别核对 Siri 和备忘录的系统创作框。仍只有千问时，无需开启千问或发送测试文字。

## 需要区分限制来源时

无需安装应用。将下方整段复制到「终端」运行。只在本机读取系统资格文件中的分类代码，不索取密码、不联网、不修改系统。只需保留「资格线索」一行。没有读取权限时直接停止，不要提权。

```bash
/usr/bin/osascript -l JavaScript <<'LAB'
ObjC.import("Foundation")
function loadPolicy(path) {
    const d = $.NSDictionary.dictionaryWithContentsOfFile(path)
    if (!d || d.isNil()) return null
    function code(domain, key) {
        const item = d.objectForKey("OS_ELIGIBILITY_DOMAIN_" + domain)
        if (!item || item.isNil()) return null
        const parent = key ? item.objectForKey("status") : item
        if (!parent || parent.isNil()) return null
        const v = parent.objectForKey(key ? "OS_ELIGIBILITY_INPUT_" + key : "os_eligibility_answer_t")
        if (!v || v.isNil()) return null
        const n = ObjC.unwrap(v)
        return (n === 2 || n === 3 || n === 4) ? n : null
    }
    const gm = "GREYMATTER", cn = "BEMBIDION", fm = "FOUNDATION_MODELS"
    const core = code(gm), region = code(cn), models = code(fm), labels = code("AI_LABELING")
    const policyInputs = [], modelInputs = []
    function input(key, name) {
        if (region === 4 && code(cn, key) === 3) policyInputs.push(name)
        if (models === 2 && code(fm, key) === 2) modelInputs.push(name)
    }
    input("DEVICE_REGION_CODE", "设备销售区")
    input("COUNTRY_BILLING", "账单地区")
    input("COUNTRY_LOCATION", "所在地")
    const policy = region === 4 || labels === 4 ? "存在大陆策略信号" :
        modelInputs.length ? "仅设备端模型有地区限制线索" : "大陆策略未确认"
    const match = code(gm, "DEVICE_AND_SIRI_LANGUAGE_MATCH")
    const device = code(gm, "DEVICE_LANGUAGE"), siri = code(gm, "SIRI_LANGUAGE")
    const language = match === 2 ? "语言不匹配" :
        device === 2 || siri === 2 ? "语言可能受限" :
        match === 3 && device === 3 && siri === 3 ? "语言匹配" : "语言未确认"
    const parts = []
    if (policyInputs.length) parts.push("地区策略输入 " + policyInputs.join("、"))
    if (modelInputs.length) parts.push("设备端模型输入 " + modelInputs.join("、"))
    const line = "资格线索 · " + policy + " · " + (parts.join(" · ") || "未确认具体地区因素") + " · " + language
    return {line: line, full: core === 2 || core === 4, useful: region === 4 || labels === 4 || parts.length || match === 2 || device === 2 || siri === 2}
}
function run() {
    let fallback = null
    for (const folder of ["eligibilityd", "os_eligibility"]) {
        try {
            const result = loadPolicy("/private/var/db/" + folder + "/eligibility.plist")
            if (result && result.full) return result.line
            if (result && result.useful && !fallback) fallback = result.line
        } catch (_) {}
    }
    return fallback || "资格线索 · 未读到可识别的记录"
}
LAB
```

## 如何判读

| 结果 | 可以得出的结论 |
| --- | --- |
| 地区策略输入 设备销售区 | 销售区出现在地区策略记录中。若两个入口都显示千问，这与 Apple 公布的大陆购买条件吻合，仍无法证明这是 ChatGPT 被拒绝的唯一原因 |
| 设备端模型输入 设备销售区 | 设备端模型存在地区限制线索。即使另一条记录出现大陆策略信号，也不能把这里的销售区归到那条记录上 |
| 旧版只显示「设备销售区」 | 旧版合并了两类输入，无法从旧报告反推信号来源 |
| 账单地区或所在地 | 对应的资格输入出现地区相关信号。没有读取账单内容、国家名称或坐标，不据此推断实际居住地 |
| 仅设备端模型有地区限制线索 | 不足以判断 Siri 或 ChatGPT 的地区资格 |
| 语言不匹配或可能受限 | 在系统中核对语言。语言恢复后，服务地区要求仍然适用 |
| 未确认或未读到 | 没有足够证据，不等同于允许或拒绝 |

这些字段是未公开的实现细节，取值解释参考[上游的地区与语言判断](https://github.com/yushu-ing/MacOverseas/blob/37ca58b6cbaec41bb02aa11889f2372cf386550d/Sources/CompanionCore.swift#L371-L461)。上表只用于定位线索，不能还原 Apple 内部写入不可用标志的完整决策。不会读取 Apple 账户、账单、定位数据库、Siri 请求或备忘录内容。

[Apple 中国大陆适用条件](https://support.apple.com/zh-cn/127035) · [系统创作中的千问](https://support.apple.com/zh-cn/guide/mac-help/mchldcd6c260/mac) · [ChatGPT 选项缺失时的核对方法](https://help.openai.com/en/articles/10269382-setting-up-chatgpt-with-apple-intelligence)
