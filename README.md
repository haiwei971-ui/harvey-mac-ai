# Harvey Siri Lab 0.2.0 Beta 3 · Build 9

[Beta 3 连接指南](Lab/CONNECT.md) · [真机验收单](Lab/BETA.md) · [还原说明](Lab/README.md) · [独立构建记录](https://github.com/haiwei971-ui/harvey-mac-ai/actions/workflows/siri-lab.yml?query=branch%3Aexperimental%2Fsiri-lab)

**Apple 芯片 · macOS 27.3+ · 内测构建**。国行 Mac 仅显示千问时，可用 Harvey 的 Siri 动作和右键服务调用已审核的 ChatGPT 快捷指令或 OpenAI API，无需更改系统保护。系统的 ChatGPT 扩展仍由 macOS 提供。Harvey 不替换 Compose with Qwen。请区分独立功能和系统验收，二者均待真机验证。旧版系统实验涉及第三方内核组件，与新功能无关。

---

下方是 [主分支](https://github.com/haiwei971-ui/harvey-mac-ai/tree/main) 的独立 API 工具说明。两个应用的安装包和设置分开管理。

# Harvey Mac AI

[![macOS build and tests](https://github.com/haiwei971-ui/harvey-mac-ai/actions/workflows/macos.yml/badge.svg?branch=main)](https://github.com/haiwei971-ui/harvey-mac-ai/actions/workflows/macos.yml)
**开发预览** · macOS 27.3+ · SwiftUI · [English](docs/English.md)

在国行 Mac 上用自己的 **DeepSeek 密钥**，或连接兼容 OpenAI Chat Completions 的自有 API。可以在菜单栏提问、对选中文字做翻译、润色和摘要，也可以让「快捷指令」把一个问题交给指定模型。另支持本机 Ollama 和 LM Studio。

Harvey 独立运行。它保留系统的千问扩展、Siri 默认回答和苹果写作工具，不改地区、代理、证书信任或 SIP。API 调用可能产生费用，失败时不会自动切换服务。

[构建与运行](#构建与运行) · [预览包与验证](#预览包与验证) · [国行 Mac 自检](docs/DeviceCheck.md) · [使用 Siri](docs/Shortcuts.md) · [路线图](docs/Project.md) · [隐私边界](SECURITY.md)

## 国行 Mac 使用其他模型

先将解压或构建得到的完整应用放入「应用程序」，启动后会直接显示主窗口。使用 API 无需安装 Ollama。

1. 选 **DeepSeek**，保留默认的 `deepseek-flash` 或选择 `deepseek-v4-pro`。确认显示 [DeepSeek 官方地址](https://api-docs.deepseek.com/zh-cn/) `https://api.deepseek.com`。如果用自己的网关，选择 **自有 API**，填入 HTTPS 基础地址和实际模型名。
2. 仅在本机应用的「新 API 密钥」栏输入密钥，点 **保存到钥匙串**。保存时不会向服务商发请求。不要在聊天、命令行、截图或 GitHub 上分享密钥。
3. 点 **国行自检**，确认购机地区。程序核对实际 macOS 版本，只向选中的服务发送一次固定中文问题。回复含「水果」时显示 `expected-Chinese-term=yes`。只有想另测连通性时才需点「测试连接」。
4. 输入自己的问题，点 **发送到远程**。要接入快捷指令，另点 **绑定并复制 API 命令**，按[快捷指令指南](docs/Shortcuts.md)设置。

自检只验证这条 API 路径和回复内容。报告标注请求的模型，无法证明服务商内部实际运行的模型。国行 Mac 真机结果、真实 API 调用及 Siri 语音仍[待验收](https://github.com/haiwei971-ui/harvey-mac-ai/issues/1)。

### 配置 OpenAI 或其他自有 API

在 **Custom API（自有 API）** 下点 **Use OpenAI（填入 OpenAI）**，应用会填入 `https://api.openai.com/v1` 和 `gpt-5.4-mini`。也可以手动填写其他兼容地址和模型。预填按钮不会发请求或修改钥匙串。使用自己的 [OpenAI API 密钥](https://platform.openai.com/api-keys)，确认账户有调用权限后再点 **Save key（保存到钥匙串）**。可在「测试连接」前修改模型名。

切到浏览器复制内容时，窗口保持打开。自第 5 号构建起，应用显示在程序坞和应用切换器中。

- 关闭窗口后，可点菜单栏气泡、程序坞图标或在「应用程序」中再次打开。应用在前台时也可按 `⌘1`。
- 红色关闭按钮或 `⌘W` 会清除未保存的密钥和对话内容。本次运行中的自有 API 地址与模型名草稿仍在。
- 彻底退出请按 `⌘Q` 或在程序坞图标的菜单选择「退出」。下次启动只恢复已保存的配置。

## 构建与运行

最低系统要求为 **macOS 27.3**，支持后续版本。建议使用带有 macOS 27.3 或更新 SDK 的完整 Xcode。选好 Xcode 并完成首次启动，确保 `xcrun --sdk macosx --show-sdk-version` 显示符合条件的版本。仅安装命令行工具无法生成系统所需的动作数据。

```bash
git clone https://github.com/haiwei971-ui/harvey-mac-ai.git
cd harvey-mac-ai
swift test
bash scripts/build-app.sh
open "dist/Harvey Mac AI.app"
```

点按菜单栏的对话气泡图标，选择服务，填写实际可用的模型标识。选择本机服务后，点击「本机自检」发送固定中文问题。报告出现 `text=yes han=yes` 表示模型返回了包含汉字的文本。选择 DeepSeek 或自有 API 时，可点击「测试连接」发送固定短句，可能消耗少量 API 额度。

| 服务 | 地址 | 使用前准备 |
| --- | --- | --- |
| [DeepSeek](https://api-docs.deepseek.com/zh-cn/) | `https://api.deepseek.com` | 使用自己的 DeepSeek API 密钥，预设使用非思考模式 |
| [Ollama](https://docs.ollama.com/api/openai-compatibility) | `127.0.0.1:11434/v1` | 启动本机服务，用 `ollama list` 查看已下载的模型名 |
| [LM Studio](https://lmstudio.ai/docs/developer/openai-compat) | `127.0.0.1:1234/v1` | 加载本机模型并启动默认端口的服务，复制模型标识 |
| 自有 API | 例如 `https://example.com/v1` | 输入服务商提供的 HTTPS 基础地址与模型名，单独把 API 密钥保存到钥匙串 |

应用自动追加 `/chat/completions`。基础地址中请勿放入密码、密钥或查询参数。远程服务需支持 Bearer 认证和非流式文本回答。菜单栏默认只发送本次问题。

## 处理选中文本

将完整应用放到「应用程序」目录，打开一次。在支持 macOS 服务的应用中选中文字，通过「服务 → Harvey Mac AI」选择 **翻译、润色或摘要**。也可直接点菜单栏里的「文本工具」，自行输入或粘贴文字。

1. 窗口会显示可编辑的原文。翻译与摘要可选简体中文或英语，润色保留原文语言。
2. 每次打开时默认选本机服务。可点「开始处理」使用本机模型。也可以主动切换到 DeepSeek 或自有 API，点击「发送到远程…」，核对地址和模型后点「仅发送本次」。取消确认不会发出请求。
3. 在预览区核对结果，再点「复制结果」。应用不会覆盖源文档。关闭窗口或换一段选区会取消当前等待并清空预览。

每次最多输入 65,536 字节的 UTF-8 文本。模型名和自有 API 地址取自打开窗口时的菜单栏设置，在工具窗口临时改名不影响菜单栏和 Siri。选区不会进入多轮对话。详情见[设备验收步骤](docs/DeviceCheck.md#验收选区和对话隔离)。

## 在菜单栏追问

先选好模型，再打开 **多轮对话**。同一服务和模型最多带上最近 4 轮完整问答，历史限 32 KiB，当前问题和历史合计最多 64 KiB。超限时先移除较早的完整轮次。选择 DeepSeek 或自有 API 时，保留下来的历史也会随下一问发送给该服务。

历史只存于内存。闲置 10 分钟后，或切换服务、地址、模型、保存或删除密钥、点击「清空」时，应用会清除历史并关闭多轮模式。切回来也不会恢复。开启或关闭多轮模式时会清空输入框和回答。自检、快捷指令、命令行和文本工具始终独立。

## 通过 Siri 提问

**DeepSeek 或自有 API**　选择「绑定并复制 API 命令」并确认。创建名为「问我的 DeepSeek」的快捷指令，串联「请求输入」「运行 Shell 脚本」「显示结果」，将命令粘贴进脚本，输入选标准输入。先手动测试，再试用 Siri 唤起。命令运行时可使用已保存的密钥发送本次输入并产生费用，仅用于可信的指令。解除绑定、重新绑定或在应用内更新对应密钥会让旧命令失效。

**本机模型**

1. 在 Ollama 或 LM Studio 下点「本机自检」，确认模型可用，再点 **设为 Siri 模型**。
2. **临时签名预览包** 请点 **复制兼容命令**。在「快捷指令」里添加「请求输入」「运行 Shell 脚本」「显示结果」。将命令粘贴到第二步，输入传递选标准输入。
3. **带 Apple 开发团队签名的实验构建** 可尝试直接添加「询问本机模型」，以它代替脚本步骤。先手动运行，再用 Siri 唤起「问我的模型」。详见[设置和签名指南](docs/Shortcuts.md)。

两种绑定彼此独立，换模型须重新绑定。原生动作只请求本机服务，不读取远程密钥，网络时限为 20 秒。Siri 听写及本机服务自身的联网行为由各自设置决定。旧版 `--ask` 命令仍可用。

**验收状态**　此前测试机曾发现原生动作，但执行时系统无法取得临时签名的开发团队标识。应用内直调和系统调度是两项不同的测试。macOS 27.3 及以上的原生执行、国行 Mac 语音、真实 LM Studio 均待[设备验收](docs/DeviceCheck.md)。本仓库尚未发布正式版。

## 可选的本机模型对照

启动 [Ollama](https://ollama.com/)，运行 `ollama pull gemma3:1b`。在菜单栏选择 Ollama，点 **国行对照**。程序验证中文回应、已加载模型家族和完整摘要。普通本机提问可改用其他已下载的模型。详见[国行验收](docs/DeviceCheck.md)。

## 预览包与验证

在 [GitHub Actions](https://github.com/haiwei971-ui/harvey-mac-ai/actions/workflows/macos.yml) 中选择通过的主分支推送记录，在 Artifacts 下查看构建产物。后缀为 `build-only` 的包未在目标系统上运行。此时 CI 分别运行核心库单元测试与独立的 Gemma 3 接口测试，应用仅完成交叉构建与静态检查。后缀为 `preview` 的包还通过了符合最低系统要求的启动与本机推理测试。这两种产物均不代表 Siri 语音验收通过。需要登录 GitHub，构建产物保留 14 天。解开外层归档，在包含 `SHA256SUMS` 的目录中运行 `shasum -a 256 -c SHA256SUMS` 核对内层 ZIP。

预览包仅面向 Apple 芯片 Mac，采用临时签名，尚未通过 Developer ID 签名和 Apple 公证。若 macOS 阻止打开，请保留安全设置并按上面的步骤从源码构建。

CI 分别检查系统、SDK、包配置和可执行文件的最低系统版本。在符合条件的机器上，还会运行单元测试、中文输入、重定向拒绝与错误处理检查。手动重跑 `python3 scripts/smoke.py` 前请确保本机端口 11434 和 1234 空闲。该脚本会在这两个端口短暂运行模拟服务。

## 项目来源

交互思路受到 [SirilLM/siri-llm](https://github.com/SirilLM/siri-llm) 启发。本仓库使用独立编写的 Swift 实现，通过用户主动选择的入口调用模型，未引入上游代理脚本。项目与 Apple 及模型服务商无隶属关系。
