# Harvey Session · Beta 3 Build 17

Apple 芯片 Mac，macOS 27.3 及以上。**国行原生接入未通过。** 这份独立实验版处理系统已经允许使用扩展时的设置与偏好。它不能改变设备的服务资格。

## 你的 Mac 是否适合本次实验

| 当前状态 | 建议 |
| --- | --- |
| Siri 和 Compose 只有千问，偏好已经是 ChatGPT，且 ChatGPT 标记不可用 | 到此停止。请勿重复刷新或重写偏好。若看到 Qwen works with Mac and Siri，请点 Not Now。 |
| 系统设置已列出可用的 ChatGPT | 直接使用系统设置，无需更改偏好。 |
| 两处仍显示千问，偏好是千问，助手开关明确为关，两个提供方均未被标记为不可用 | 只有系统和缓存均有明确的非大陆记录，且通过限制检查，才会出现可选的偏好实验。 |
| 仅看到 Write with Siri、校对结果或其他应用的回答 | 仍需单独核对系统 Compose 的提供方。 |

## 手动确认与还原

- 先退出旧版，核对压缩包的 SHA256SUMS。应用使用临时签名，未经 Apple 公证。若系统拒绝打开，请停止，不必更改启动安全设置。请勿同时运行完整实验版和独立版。
- 打开 Siri 设置，按实际界面选择「只有千问」或相应选项。在备忘录用虚构段落打开「写作工具 → 创作」，记录提供方。两处均为千问时请勿发送文本。
- 若出现「尝试选择系统 ChatGPT」，请先退出「系统设置」，再查看并确认这一次操作。Harvey 将千问的标识保存到本机 Harvey 的偏好，重新检查系统状态，随后仅尝试修改当前用户的 selectedLLMId。该字段未公开，系统可能忽略或还原它。每次确认仅用一次，2 分钟后失效。
- 读回偏好后自行重新打开 Siri 设置。若仍仅有千问，停止尝试。要还原时，请先在系统中关闭扩展并退出「系统设置」，再单独确认「还原千问偏好」。若原选择已经恢复，可单独清除还原记录。记录异常或当前选择不明确时保留记录，不覆盖新选择。
- 独立版与完整实验版共用该还原记录。关窗、退出和删除应用都不会还原偏好。若写入结果不明，请保留应用及还原记录，在核对前不要继续切换。

## 系统原生验收

1. 打开「系统设置 → Apple 智能与 Siri」。若有 Set Up Extensions，先展开。仅在确认是 ChatGPT 时选择 Set Up 或 Use Extension。授权和登录由本人在系统中操作。直达链接可能被系统重定向，看到 Qwen 请点 Not Now。
2. 确认 ChatGPT 已开启，向 Siri 提问 “Ask ChatGPT what twelve plus seven is.”，核对回答来源和结果 19。
3. 在新备忘录中打开 Writing Tools → Compose。仅在面板明确显示 Compose with ChatGPT 时请求一封明天下午三点开会的邀请函，核对来源和时间。
4. 两项实际返回都由本人确认。若记录仍标记 ChatGPT 不可用，独立版会标出冲突。切回应用检测到记录变化时，旧的手动结果和待确认操作失效。

本版不装载内核扩展，不运行助手进程，不修改系统资格、开关、地区、账户或网络，不发送测试内容。不包含第三方模型客户端、千问桥接或服务刷新。Harvey 不读取屏幕、对话和备忘录。

[Apple 的 ChatGPT 设置说明](https://support.apple.com/guide/mac-help/turn-on-chatgpt-mchlfc5cf131/mac) · [系统创作与千问](https://support.apple.com/zh-cn/guide/mac-help/mchldcd6c260/mac) · [系统创作与 ChatGPT](https://support.apple.com/guide/mac-help/writing-tools-write-improve-summarize-mchldcd6c260/mac)

## 编译与测试

在具备 Xcode 的 Apple 芯片 Mac 上，从仓库根目录执行 `bash Lab/build-session.sh`。无需第三方源代码。脚本先用内存替身运行选择和还原测试，再构建部署目标为 macOS 27.3 的应用。输出位于 `dist/session`。测试不会写入系统偏好。
