# 国行 Mac 的系统 ChatGPT 扩展

**Build 18 · [重启后的原生设置与还原](SESSION.md)**。重启后打开 Harvey Session，自动复核系统记录。可选保存重启前的状态作对照。Harvey 不会自动切换偏好、接管外部组件或强制修改资格。只有 Siri 和系统 Compose 均明确显示 ChatGPT 并实际返回结果，才可手动通过。国行真机仍待验收。

**目前未通过原生验收。** 若系统只有 Qwen，且备忘录显示 Compose with Qwen，这两处已足以判定未通过。无需向千问发送内容，也无需重复校对。

## MacOverseas 对照结果

[Harvey 固定的版本](upstream.json)与 MacOverseas 1.3.1 使用相同的区码组件可执行文件，Git blob 为 22330a772bf739793a1b45b0e00227ffc5741339。这只能说明两个版本的该文件相同。系统分配哪些扩展仍需单独验证。

[上游扩展检查](https://github.com/yushu-ing/MacOverseas/blob/37ca58b6cbaec41bb02aa11889f2372cf386550d/Sources/CompanionCore.swift#L3380-L3566)允许千问桥接状态满足部分条件。在原生路径上，这一步会打开 Siri 设置，由 macOS 提供扩展列表。Harvey 不接受桥接结果。

### 27.3 国行实测更新

- Siri 的扩展栏只有 Qwen，创作面板显示 Compose with Qwen。偏好曾指向 ChatGPT，扩展记录又把 ChatGPT 标为不可用。
- Build 15 的用户服务刷新返回失败。旧版把启动失败和命令退出错误归为同一提示，不能据此断定具体原因。
- 系统收到了包含 `setUpChatGPT` 的请求，却打开 Qwen Extension 的引导页。该页同时列出 Siri 和写作工具。URL 参数不能用来选择提供方，打开引导也不能证明已经启用或发出请求。
- [同一系统版本的另一台 CH/A Mac mini](https://github.com/SkyBlue997/enableMacosAI/issues/141#issuecomment-7864459339)报告设备端模型和 PCC 可用，Siri AI 仍有差异。该用户未同时验证 ChatGPT 扩展和 Compose。不可据此要求退出 iCloud、更换账户或降低系统保护。
- [上游作者的答复](https://github.com/yushu-ing/MacOverseas/issues/14#issuecomment-7860137722)提到对 27.3 的支持。上游的国行原生分支涉及第三方内核组件，独立版没有这个组件。另一条桥接路径保留千问界面，无法满足本项目的验收标准。

### Build 15 的实际改动

| 上游流程 | Harvey 的处理 |
| --- | --- |
| [前置条件与地区分支](https://github.com/yushu-ing/MacOverseas/blob/37ca58b6cbaec41bb02aa11889f2372cf386550d/Sources/LaunchpadLogic.swift#L351-L433) | 账户、所在地、设备销售区和网络条件各自影响上游判断。没有证据表明修改显示格式就会提供 ChatGPT。独立会话版不包含改变这些条件的操作。 |
| [操作成功后刷新当前用户服务](https://github.com/yushu-ing/MacOverseas/blob/37ca58b6cbaec41bb02aa11889f2372cf386550d/Sources/main.swift#L1426-L1433) | 旧版仅处理用户缓存与资格不一致的情形。Build 15 曾在已选 ChatGPT 且两个入口仍显示千问时允许单独授权一次。Build 16 已移除此分支。该操作只排除旧会话，无法迫使 macOS 更改资格。 |
| [手动刷新 Siri 和 PCC](https://github.com/yushu-ing/MacOverseas/blob/37ca58b6cbaec41bb02aa11889f2372cf386550d/Sources/main.swift#L3929-L3963) | 只请求重载当前用户的生成服务。保留五分钟间隔，不重启网络、云计算和软件透明度服务，不在重启或登录后自动运行。 |
| 系统提供方生效 | 服务刷新已获受理后，异步等候系统重新读取偏好。两处的实际响应仍需在系统中分别验证。 |

完整实验版还支持一种情况。系统已报告非大陆策略特征，当前区码明确且非 CH/A，系统已选 ChatGPT 并未标记不可用，但创作仍显示千问，系统设置显示千问或已启用 ChatGPT。该情况下可单独确认刷新。Build 16 完整实验版仅保留区码明确且非 CH/A 的两种刷新情形。

[27.3 RC 记录](https://github.com/SkyBlue997/enableMacosAI/issues/141)和[27.3 正式版记录](https://github.com/SkyBlue997/enableMacosAI/issues/142)的图片均显示 ChatGPT 已开启。图片未同时记录原始销售区及备忘录的 Compose with ChatGPT，无法据此判定国行机通过两项验收。

宿主构建会用 [public_sdk.py](public_sdk.py) 检查 macOS SDK 公开头文件和 Swift 接口中的候选名称。此检查只用于定位值得审核的公开声明，不能推断特定设备的资格，也无法证明某项接口一定不存在。

## 核对系统入口

| 系统位置 | 符合要求的表现 | 仍未通过的情况 |
| --- | --- | --- |
| 系统设置 → Apple 智能与 Siri → 扩展 | 可选择并开启 ChatGPT，直接向 Siri 提问能得到标明 ChatGPT 来源的回答 | 只有 Qwen（含 Off）、ChatGPT 灰色、只运行了其他应用动作 |
| 备忘录 → 写作工具 → 创作 | 系统面板显示 Compose with ChatGPT 或对应的本地化名称，能直接用它生成正文 | Compose with Qwen、仅有 [Write with Siri](https://support.apple.com/guide/mac-help/siri-ai-write-with-siri-ipho54eqrx4ms3j/27/mac/27)、未标明提供方、仅校对或改写成功 |

如果系统提供「设置扩展」（Set Up Extensions），先展开列表。若其中出现 ChatGPT，请按照 [Apple 的系统设置说明](https://support.apple.com/zh-hans/guide/mac-help/mchlfc5cf131/27/mac/27) 启用，再分别验证两处。无需在 Harvey 输入 API 密钥。

## 只有千问时

如果记录同时显示「偏好 ChatGPT」「ChatGPT 标记不可用」和「Siri 助手标志 开」，已保存的选择无法解释实际入口。助手标志不含提供方身份，千问未标记不可用也不代表千问已开启。此时无需重写偏好、启用千问或重复校对。这些字段无法说明限制的具体原因。

切回 Harvey 时会只读复查区码、地区输入、缓存和提供方记录。记录未变时保留核对结果。记录变化后取消待确认操作并清除旧结果，避免将上一次的通过状态套用到新的设置。旧缓存路径仍要求明确的非 CH/A 区码。另见上面的单次会话试验。检测到大陆策略信号时暂停写入扩展偏好。

如果旧命令只返回「状态未知」，请用[只读检查](READ-ONLY.md)区分未读到列表、没有 ChatGPT 项和缺少不可用标志。无需发送原始配置。检查结果不会打开或切换任何服务。

### Build 18 重启后接续

打开 Harvey Session 或返回前台会重新读取当前状态，需要连续两次结果一致才显示操作。保存的对照不参与任何写入决定，外部安装不会获得 Harvey 的管理权限。程序不安装登录项，不调用资格刷新命令。完整流程见[重启后接续](SESSION.md)。

Apple 分别说明了 [Siri Classic](https://support.apple.com/guide/mac-help/turn-on-and-activate-siri-mchlb66b4ad6/27/mac/27) 和 [Compose with ChatGPT](https://support.apple.com/guide/mac-help/writing-tools-write-improve-summarize-mchldcd6c260/mac)。只出现 Write with Siri 时，开启 ChatGPT 的 Siri 用户可以自行评估经典模式。是否出现 ChatGPT 仍由系统决定，重新选择 Siri 模式不会授予资格。

### Build 17 独立版

独立版只编译系统设置导航、提供方偏好切换与还原。若系统只显示千问且仍将 ChatGPT 标为不可用，不会写入。若两项均未标记不可用、系统明确报告非大陆策略特征、缓存也明确为其他地区，且同时满足下方偏好实验的条件，可对单次操作授权。写入前后均核对记录。用户界面与系统记录冲突时不显示通过。详见[操作范围与还原](SESSION.md)。

### Build 12 的提供方偏好实验

系统设置和备忘录的实际界面优先。若系统已经列出 ChatGPT，直接按 Apple 的设置流程操作。若两处均显示千问，Harvey 会对照当前用户的[提供方记录](https://github.com/yushu-ing/MacOverseas/blob/v1.3.1/Sources/CompanionCore.swift#L1509-L1557)。历史选择、曾经启用的次数、当前服务资格相互独立。

| 当前记录 | Harvey 的处理 |
| --- | --- |
| 曾选 ChatGPT，但系统标记其不可用 | 不改提供方。即使此前启用过也不能用旧记录推断可用 |
| ChatGPT 标志缺失、格式不明、Siri 助手标志为开或未知、选择受管理或发现访问限制 | 不写入提供方偏好 |
| 两个入口显示千问，原选择为千问、Siri 助手标志为关，两条提供方记录可识别，ChatGPT 的 unavailable 明确为 false | 其他检查通过后，可单独确认「尝试选择系统 ChatGPT」 |

使用未公开的偏好项存在失效和被系统重置的风险。该实验只处理原有偏好与当前系统记录可能不一致的情形。无法增加未提供的扩展或改变服务资格。设备端模型的 deviceNotEligible 单独不能决定这一项。

1. 在「系统设置」中核对扩展，退出「系统设置」后再确认。Harvey 不会代为退出应用，不要求密码。
2. 先将原选择记入 Harvey 自己的用户偏好，读回核对后，仅尝试更新当前用户的 selectedLLMId。不会写入开关、不可用标志、启用次数、账户、授权或地区。不会在后台持续写入。
3. 重新打开「系统设置」核对是否出现 ChatGPT。若出现，请自行决定是否启用。若仍是千问，本次未通过。请勿重复操作。即使偏好读回成功也必须分别核对 Siri 与备忘录的 Compose。
4. 还原时由本人先关闭扩展、退出「系统设置」，在 Harvey 重新检测，再单独确认「还原千问偏好」。仅在仍选中 ChatGPT 且存在原选择记录时写回。已是千问时只清除 Harvey 的记录。未知选择、受管理或 Siri 助手标志没有明确为关时保留记录，不覆盖新选择。

真机实际效果尚未确认。若系统禁止访问相关偏好、未暴露该项或忽略写入，Harvey 不会提权。旧版本没有这一项的还原功能。

### 与 MacOverseas 1.3.1 的区别

[原帖](https://x.com/xiaoyuboi/status/2134155808917365029) 提到两种功能。[上游代码](https://github.com/yushu-ing/MacOverseas/blob/v1.3.1/Sources/CompanionCore.swift#L3515-L3559) 在千问桥接运行时也会检查千问开关，并将其计入「ChatGPT 扩展」的步骤。Harvey 不接入该桥接，不以第三方工具的卡片、网络探测或模型自述作为通过依据。

Build 11 参照[上游地区判断](https://github.com/yushu-ing/MacOverseas/blob/v1.3.1/Sources/CompanionCore.swift#L371-L409)，独立实现了更严格的判断。系统资格文件和用户缓存都属于未公开的实现细节，可能过时。不会读取账单国家、账户、定位数据库或备忘录。

| 观察 | 处理 |
| --- | --- |
| 仅有大陆策略信号或设备端模型不可用报告 | 单凭这些信号不提供刷新。无须重复校对或向千问发送文字 |
| 区码明确且非 CH/A，系统报告非大陆策略特征，用户缓存仍指向大陆，应用可使用设备端模型 | Siri 只有千问，或 Siri 已开启 ChatGPT 而创作仍显示千问时，可单独确认刷新用户服务。现有保护检查仍适用 |
| 资格与缓存冲突，但数据不足或服务未就绪 | 暂停新的系统实验。保留已有还原操作 |
| 设置页只有千问，创作已显示 ChatGPT | 不修改配置，重新核对系统提供方 |

刷新会重启当前用户的生成服务，可能中断进行中的请求。请先保存工作。每次打开程序最多尝试一次，不需要管理员权限。系统可能拒绝请求，即使执行成功也不能证明出现了 ChatGPT。仍需重新打开系统设置和备忘录核对实际结果。

### Apple 的可用性条件

- Apple 将[中国大陆购买的 Mac](https://support.apple.com/zh-cn/guide/mac-help/iph0193a9d54/mac)列为千问适用情形之一。[中国大陆的 Apple 智能](https://support.apple.com/zh-cn/127035) 支持英语和简体中文。使用英语不能证明系统已经切换提供方。
- 在「屏幕时间 → 内容与隐私 → 智能与 Siri」核对[写作工具和智能扩展限制](https://support.apple.com/zh-hans/guide/mac-help/mchl1885610b/mac)。受管理设备还可能有[外部智能使用限制](https://support.apple.com/guide/deployment/depedd7d23ef/web)。这些设置允许使用时，仍需系统本身提供 ChatGPT。
- Apple 的[写作工具](https://developer.apple.com/documentation/appkit/writing-tools)使用系统提供的模型。[App Intents](https://developer.apple.com/documentation/AppIntents/bringing-custom-actions-and-content-to-siri) 可以向 Siri 提供应用动作。未找到可用这两个公开接口把系统千问切换成 ChatGPT 的方法。
- 设备端模型状态、区码、定位、校对结果和运行测试是否成功均不能代替系统界面的证据。不要为核对入口降低系统保护。

本版不读取屏幕、备忘录内容或 Siri 对话。验收记录由测试者手动填写，重新检测或关窗后清空。只有两个入口及实际返回均获确认，才显示手动通过。
