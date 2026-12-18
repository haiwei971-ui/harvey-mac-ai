# Harvey Siri Lab

**独立实验版 · Apple 芯片 · macOS 27.3 或更新系统 · 尚未在国行实机验证。** 此目录只用于实验分支。请先阅读本文再决定是否继续。日常使用的 [Harvey Mac AI](https://github.com/haiwei971-ui/harvey-mac-ai/tree/main) 不含这些系统组件，二者不能相互替换。

目标是使用「系统设置 → Siri → 扩展」里的 ChatGPT，并由系统提供 Siri 问答与写作工具。打开本应用只做本地检测，不会读取 Harvey Mac AI 的密钥。参考 [原文](https://x.com/xiaoyuboi/status/2133488639237869852) 和 [MacOverseas](https://github.com/yushu-ing/MacOverseas/tree/d974b6f1a4601fafa8be11a945a70cf7a9072f7d)。

## 先看风险

第三方区码组件运行于内核，需由机主在恢复环境中调整启动安全策略及扩展签名策略。这会削弱系统防护，可能导致无法启动、系统升级异常或无法运行 iPhone 和 iPad 应用。定位实验会改变全机位置并尝试锁定国家码，可能影响导航和其他依赖位置的服务。若之前拖动窗口或文件的异常仍未解决，先停止测试。请勿在唯一的工作机、受管理设备或没有可恢复完整备份的机器上尝试。

目前没有国行 27.3+ 真机验收记录，不能保证 ChatGPT 扩展出现或服务可用。系统区码、Apple 智能资格、账户、语言、屏幕使用时间及服务地区均可能影响结果。即使只显示千问，也请先阅读 [Apple 的千问适用条件](https://support.apple.com/zh-cn/guide/mac-help/iph0193a9d54/mac) 和 [ChatGPT 设置说明](https://support.apple.com/zh-hans/guide/mac-help/mchlfc5cf131/27/mac/27)。系统提供的 ChatGPT 可选择不登录，Harvey 不提供账户、代理或 API 额度。

## 还原与故障

保留此版本安装包和备份。若定位曾经更改，先点「恢复定位与国家码」，确认没有报告部分失败。再点「卸载区码组件与启动项」，重启后复查区码和组件文件。最后在恢复环境中恢复原有 SIP 与启动安全策略。参见 [Apple 的启动磁盘安全设置](https://support.apple.com/zh-cn/guide/mac-help/mchl768f7291/27/mac/27)。如果卸载或还原失败，保留备份和错误信息，停止继续更改或升级。删除应用不会撤销系统改动。
