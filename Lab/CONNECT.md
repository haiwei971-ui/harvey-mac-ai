# 国行 Mac 的系统 ChatGPT 扩展

**目前未通过原生验收。** 若系统只有 Qwen，且备忘录显示 Compose with Qwen，这两处已足以判定未通过。无需向千问发送内容，也无需重复校对。

## 核对系统入口

| 系统位置 | 符合要求的表现 | 仍未通过的情况 |
| --- | --- | --- |
| 系统设置 → Apple 智能与 Siri → 扩展 | 可选择并开启 ChatGPT，直接向 Siri 提问能得到标明 ChatGPT 来源的回答 | 只有 Qwen（含 Off）、ChatGPT 灰色、只运行了其他应用动作 |
| 备忘录 → 写作工具 → 创作 | 系统面板显示 Compose with ChatGPT 或对应的本地化名称，能直接用它生成正文 | Compose with Qwen、未标明提供方、仅校对或改写成功 |

如果系统提供「设置扩展」（Set Up Extensions），先展开列表。若其中出现 ChatGPT，请按照 [Apple 的系统设置说明](https://support.apple.com/zh-hans/guide/mac-help/mchlfc5cf131/27/mac/27) 启用，再分别验证两处。无需在 Harvey 输入 API 密钥。

## 只有千问时

- Apple 将[中国大陆购买的 Mac](https://support.apple.com/zh-cn/guide/mac-help/iph0193a9d54/mac)列为千问适用情形之一。[中国大陆的 Apple 智能](https://support.apple.com/zh-cn/127035) 支持英语和简体中文。使用英语不能证明系统已经切换提供方。
- 在「屏幕时间 → 内容与隐私 → 智能与 Siri」核对[写作工具和智能扩展限制](https://support.apple.com/zh-hans/guide/mac-help/mchl1885610b/mac)。受管理设备还可能有[外部智能使用限制](https://support.apple.com/guide/deployment/depedd7d23ef/web)。这些设置允许使用时，仍需系统本身提供 ChatGPT。
- Apple 的[写作工具](https://developer.apple.com/documentation/appkit/writing-tools)使用系统提供的模型。[App Intents](https://developer.apple.com/documentation/AppIntents/bringing-custom-actions-and-content-to-siri) 可以向 Siri 提供应用动作。未找到可用这两个公开接口把系统千问切换成 ChatGPT 的方法。
- 设备端模型状态、区码、定位、校对结果和运行测试是否成功均不能代替系统界面的证据。不要为核对入口降低系统保护。

本版不读取屏幕、备忘录内容或 Siri 对话。验收记录由测试者手动填写，重新检测或关窗后清空。只有两个入口及实际返回均获确认，才显示手动通过。
