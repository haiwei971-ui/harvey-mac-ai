# Harvey Siri Lab 0.2.0 Beta 3 · Build 17

**Build 17 · [独立版原生偏好与还原](SESSION.md)**。独立版新增经本人确认的单次偏好切换和还原。仅处理系统记录中两项均未标记不可用、地区策略与用户缓存一致且均显示非大陆信号、偏好为千问、助手标志为关的情况。国行 27.3 实测中 ChatGPT 已被标记不可用，切换不会执行。若出现 Qwen Extension，请选 Not Now。

[系统接入条件](CONNECT.md) · [真机验收单](BETA.md) · [随包说明](BetaNotes.txt)

**仅限原生接入的开发分支 · Apple 芯片 · macOS 27.3+**。目标是让系统设置中的 ChatGPT 扩展和备忘录中的 Compose with ChatGPT 同时可用。国行实测尚未达标，目前不发布新安装包。

Build 9 的个人快捷指令、右键服务和 API 客户端已移出应用。此改动不会删除用户自己建立的快捷指令或钥匙串项目。旧版的实验组件从未在目标机器上证明能满足两项原生要求。此前已安装组件的用户请保留原安装包及备份。

## 只有千问时怎么读报告

Build 12 在「检测详情」里分开显示选中偏好、Siri 助手标志和 ChatGPT 不可用标志。即便偏好是 ChatGPT 且助手标志为开，系统也可能只提供千问。请根据[偏好实验与还原](CONNECT.md)判断是否适用。当前用户的提供方偏好与全机区码、定位操作相互独立。无须为偏好实验更改启动安全性。

即使 Qwen 处于 Off，也选择「只有千问」。SIP 开启时，Harvey 停用新的区码和定位实验。独立版不含服务刷新。完整实验版也不再对 CH/A 机器提供此操作。无需开启千问、授权管理员或更改安全设置。

Build 11 增加[地区策略与用户缓存核对](CONNECT.md)。初版在系统资格与用户缓存明显冲突、模型就绪且实际看到千问时，可单独确认重启当前用户的生成服务。此操作可能中断当前写作或 Siri 任务。系统可能拒绝刷新，Harvey 不会重试或提权。该操作不改变系统资格，不能保证 ChatGPT 出现。

## 先看风险

第三方区码组件运行于内核，需由机主在恢复环境中调整启动安全策略及扩展签名策略。这会削弱系统防护，可能导致无法启动、系统升级异常或无法运行 iPhone 和 iPad 应用。定位实验会改变全机位置并尝试锁定国家码，可能影响导航和其他依赖位置的服务。若之前拖动窗口或文件的异常仍未解决，先停止测试。请勿在唯一的工作机、受管理设备或没有可恢复完整备份的机器上尝试。

目前尚未完成国行 27.3+ 真机接入与还原验收，不能保证 ChatGPT 扩展出现或服务可用。系统区码、Apple 智能资格、账户、语言、屏幕使用时间及服务地区均可能影响结果。即使只显示千问，也请先阅读 [Apple 的千问适用条件](https://support.apple.com/zh-cn/guide/mac-help/iph0193a9d54/mac) 和 [ChatGPT 设置说明](https://support.apple.com/zh-hans/guide/mac-help/mchlfc5cf131/27/mac/27)。系统提供的 ChatGPT 可选择不登录，Harvey 不提供账户、代理或 API 额度。

## 还原与故障

保留此版本安装包和备份。若定位曾经更改，先点「恢复定位与国家码」，核对结果。缓存缺失或写回校验失败时，程序会保留备份。请勿手动删除。再点「卸载区码组件与启动项」，重启后复查区码和组件文件。最后在恢复环境中恢复原有 SIP 与启动安全策略。参见 [Apple 的启动磁盘安全设置](https://support.apple.com/zh-cn/guide/mac-help/mchl768f7291/27/mac/27)。如果卸载或还原失败，保留备份和错误信息，停止继续更改或升级。删除应用不会撤销系统改动。

## 在系统中验收

按[系统接入条件](CONNECT.md)核对两个入口，只有 ChatGPT 直接在系统设置和系统创作框出现时才继续测试。实际结果均由操作者确认。命令行 `--check` 只检查本机环境及组件完整性，其退出码不表示系统 ChatGPT 已接入。

## 软件边界

- [固定来源与散列](upstream.json) 记录了第三方输入。只使用 MacOverseas 的组件执行层、定位助手和 enableMacosAI 资源。没有集成第三方应用的网络测试、订阅、代理和账户功能。MacOverseas 的 MIT 许可证及 enableMacosAI 的 Apache-2.0 许可证和修改说明随应用提供。内核二进制直接来自上游，未由本仓库从源代码复现。校验值只能检查文件一致性，不能保证内核代码的安全性或兼容性。
- [构建适配](prepare.py) 限制安装器的范围。禁止接管已有安装，禁用启动参数写入、移除隔离属性、旧版文件清理及地图缓存清理。独立定位备份使用 /var/db/io.github.haiwei971.harvey-siri-lab.location-v1，仅管理员可访问。检测到备份目录不代表仍有待恢复的内容。
- 安装涉及 /Library/Extensions/RegionSpoof.kext、/Library/Application Support/MacOverseas/region-kext-load.sh 和 /Library/LaunchDaemons/com.local.regionkext.plist。安装凭据目录在 /private/var/db/io.github.haiwei971.harvey-siri-lab.region-v1。请勿与其他区码工具混用。若文件与本版不匹配，卸载会停止。
- 只读检测使用 IOKit 的当前区码、系统模型可用性、保护状态与可读取的系统资格提示。系统文件格式可能变化。扩展是否出现、是否已启用，以及两项实际回答均由操作者确认。不会读取 Apple 账户、剪贴板内容、对话或屏幕。复制状态仅包含界面显示的分类，不含密码、精确位置或原始日志。访问网页链接以及使用系统 ChatGPT 时分别受网站和系统的隐私条款约束。

## 构建和测试

在有 Apple Silicon 和 Xcode 的 Mac 上，于此分支的仓库根目录运行。构建脚本不会在本机安装组件。

~~~bash
git clone https://github.com/yushu-ing/MacOverseas.git ../MacOverseas-lab
git -C ../MacOverseas-lab checkout --detach d974b6f1a4601fafa8be11a945a70cf7a9072f7d
python3 Lab/preflight.py ../MacOverseas-lab
bash Lab/build.sh ../MacOverseas-lab
~~~

CI 禁止调用应用的系统变更入口。单独编译的宿主测试程序检查窗口、授权状态、组件完整性、机型与版本条件，并用内存替身演练定位还原。启动策略、内核加载、真实系统更改、卸载恢复、Siri 和写作工具只能在专用实机上验收。
