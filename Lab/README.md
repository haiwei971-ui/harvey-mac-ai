# Harvey Siri Lab 0.2.0 Beta 3

[连接 ChatGPT 与 OpenAI API](CONNECT.md) · [版本说明与真机验收单](BETA.md) · [随包说明](BetaNotes.txt)

**Build 9 · 独立测试版 · Apple 芯片 · macOS 27.3 或更新系统 · 本版尚未完成国行实机验收。** 此目录只用于实验分支。请先阅读本文再决定是否继续。日常使用的 [Harvey Mac AI](https://github.com/haiwei971-ui/harvey-mac-ai/tree/main) 不含这些系统组件，二者不能相互替换。

目标是使用「系统设置 → Siri → 扩展」里的 ChatGPT，并由系统提供 Siri 问答与写作工具。打开本应用只做本地检测，不会读取 Harvey Mac AI 的密钥。参考 [原文](https://x.com/xiaoyuboi/status/2133488639237869852) 和 [MacOverseas](https://github.com/yushu-ing/MacOverseas/tree/d974b6f1a4601fafa8be11a945a70cf7a9072f7d)。

## 只显示千问时如何提问和写作

直接点右上角的「提问与写作」。用自己检查过的 ChatGPT 快捷指令或单独计费的 OpenAI API，通过 Siri 动作及系统服务使用。完整设置见 [连接指南](CONNECT.md)。该功能和下方的系统实验相互独立，无需安装系统组件或调整 SIP。只有实际在系统设置中出现 ChatGPT，才走系统扩展的配置流程。

## 只有千问时怎么读报告

即使 Qwen 处于 Off，也选择「只有千问」。应用分别显示设备端模型接口状态、写作工具支持情况和你看到的 Siri 扩展。系统报告 SIP 开启时，Harvey 停用新实验，请保留现有保护。可直接按 [只读校对测试](BETA.md) 核对基础功能。无需开启千问、授权管理员或更改安全设置。

## 先看风险

第三方区码组件运行于内核，需由机主在恢复环境中调整启动安全策略及扩展签名策略。这会削弱系统防护，可能导致无法启动、系统升级异常或无法运行 iPhone 和 iPad 应用。定位实验会改变全机位置并尝试锁定国家码，可能影响导航和其他依赖位置的服务。若之前拖动窗口或文件的异常仍未解决，先停止测试。请勿在唯一的工作机、受管理设备或没有可恢复完整备份的机器上尝试。

目前尚未完成国行 27.3+ 真机接入与还原验收，不能保证 ChatGPT 扩展出现或服务可用。系统区码、Apple 智能资格、账户、语言、屏幕使用时间及服务地区均可能影响结果。即使只显示千问，也请先阅读 [Apple 的千问适用条件](https://support.apple.com/zh-cn/guide/mac-help/iph0193a9d54/mac) 和 [ChatGPT 设置说明](https://support.apple.com/zh-hans/guide/mac-help/mchlfc5cf131/27/mac/27)。系统提供的 ChatGPT 可选择不登录，Harvey 不提供账户、代理或 API 额度。

## 还原与故障

保留此版本安装包和备份。若定位曾经更改，先点「恢复定位与国家码」，核对结果。缓存缺失或写回校验失败时，程序会保留备份。请勿手动删除。再点「卸载区码组件与启动项」，重启后复查区码和组件文件。最后在恢复环境中恢复原有 SIP 与启动安全策略。参见 [Apple 的启动磁盘安全设置](https://support.apple.com/zh-cn/guide/mac-help/mchl768f7291/27/mac/27)。如果卸载或还原失败，保留备份和错误信息，停止继续更改或升级。删除应用不会撤销系统改动。

## 安装和系统扩展验收

1. 在 [独立构建记录](https://github.com/haiwei971-ui/harvey-mac-ai/actions/workflows/siri-lab.yml?query=branch%3Aexperimental%2Fsiri-lab) 选择通过的提交。下载名为 HarveySiriLab-0.2.0-beta.3-arm64 的构建产物，勿选界面测试截图，先在解压后的目录执行下面的校验命令，看到 OK 才继续。应用只有临时签名，未经 Apple 公证。若 macOS 拒绝运行，请停止并核对来源，勿全局停用安全检查。
2. 解压内层 ZIP，打开 **Harvey Siri Lab.app**。先点「打开 Siri 设置」，选择系统显示的实际状态。若可设置 ChatGPT，直接按系统提示启用，无需实验组件。灰色时先检查资源下载与屏幕使用时间。
3. 若只见千问或没有扩展，核对区码与系统提示。仅 CH/A、没有冲突组件且满足保护策略要求的机器可以尝试安装。本应用不进入恢复环境，不自动改变保护策略，不接受完全关闭 SIP。先阅读上方 Apple 文档与参考原文，确认是否愿意承担风险。
4. 安装、刷新、定位、还原、卸载各自独立。点操作，阅读影响，勾选本次确认，再由 macOS 请求授权。安装包括一个开机加载项。当前窗口不会收集密码。若取消或遇到错误，先复查状态。系统若要求批准扩展，请自行核实来源并在「隐私与安全性」处理，手动重启。
5. 重启后重新打开应用。只有在本实验版保留安装凭据、检测到扩展文件和 LL/A 且扩展列表仍未出现 ChatGPT 时，才可进一步尝试刷新资格或定位实验。定位会影响全机，**不是必选项**。部分成功时请先还原并核对结果。
6. 系统设置出现 ChatGPT 后，通过「设置」或「设置扩展」完成启用。在 Harvey 选「已开启 ChatGPT」。让 Siri 询问 ChatGPT 十二加七的结果，再用备忘录里的虚构会议时间通过系统写作工具撰写邀请函。分别核对来源及内容。只有两者均通过，才记录为「两项均已手动确认」。重新检测、变更系统状态或关闭窗口会清除这项记录。

校验内层 ZIP（无需管理员权限）

~~~bash
shasum -a 256 -c SHA256SUMS
~~~

## 只读诊断与窗口

按 ⌘R 重新检测。按 ⌘W 关窗，点击程序坞或按 ⌘1 重开。按 ⌘Q 退出。系统更改进行中若选择强制结束，系统授权的任务可能仍在执行。请勿同时启动其他安装器。建议先等待系统返回结果。

如果应用已放在「应用程序」中，也可以在终端运行只读检查。此命令不触发授权、安装或 API 请求。退出码 0 只说明系统版本符合要求且包内两类组件通过校验，退出码 2 表示版本或完整性异常。报告中不能确认的项目会标为未知。

~~~bash
"/Applications/Harvey Siri Lab.app/Contents/MacOS/HarveySiriLab" --check
~~~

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
