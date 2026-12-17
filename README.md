# Harvey Mac AI

[![macOS build and tests](https://github.com/haiwei971-ui/harvey-mac-ai/actions/workflows/macos.yml/badge.svg?branch=main)](https://github.com/haiwei971-ui/harvey-mac-ai/actions/workflows/macos.yml)
**开发预览** · macOS 27.3+ · SwiftUI · [English](docs/English.md)

在 Mac 菜单栏向自己的模型提问。可以选用本机 Ollama、LM Studio，或手动配置支持 OpenAI Chat Completions 的 HTTPS 服务。应用提供 **询问本机模型** 原生动作和兼容命令两种入口，可将回答传给「快捷指令」的后续步骤。

应用面向包括国行 Mac 在内的用户。菜单栏功能不依赖 Apple 智能或千问扩展，无需更改系统地区、代理、证书信任或 SIP。原生动作只处理你明确交给它的问题。Siri 的默认回答和苹果原生写作工具保持原样。

[构建与运行](#构建与运行) · [国行 Mac 自检](docs/DeviceCheck.md) · [使用 Siri](docs/Shortcuts.md) · [立项与路线图](docs/Project.md) · [隐私边界](SECURITY.md)

## 构建与运行

最低系统要求为 **macOS 27.3**，支持后续版本。建议使用带有 macOS 27.3 或更新 SDK 的完整 Xcode。选好 Xcode 并完成首次启动，确保 `xcrun --sdk macosx --show-sdk-version` 显示符合条件的版本。仅安装命令行工具无法生成系统所需的动作数据。

```bash
git clone https://github.com/haiwei971-ui/harvey-mac-ai.git
cd harvey-mac-ai
swift test
bash scripts/build-app.sh
open "dist/Harvey Mac AI.app"
```

点按菜单栏的对话气泡图标，选择服务，填写实际可用的模型标识。选择本机服务后，点击「本机自检」发送固定中文问题。报告出现 `text=yes han=yes` 表示模型返回了包含汉字的文本。选择远程 API 时，可点击「测试连接」发送固定短句，可能消耗少量 API 额度。

| 服务 | 地址 | 使用前准备 |
| --- | --- | --- |
| [Ollama](https://docs.ollama.com/api/openai-compatibility) | `127.0.0.1:11434/v1` | 启动本机服务，用 `ollama list` 查看已下载的模型名 |
| [LM Studio](https://lmstudio.ai/docs/developer/openai-compat) | `127.0.0.1:1234/v1` | 加载本机模型并启动默认端口的服务，复制模型标识 |
| 远程 API | 例如 `https://example.com/v1` | 输入服务商提供的 HTTPS 基础地址与模型名，单独把 API 密钥保存到钥匙串 |

应用自动追加 `/chat/completions`。基础地址中请勿放入密码、密钥或查询参数。远程服务需支持 Bearer 认证和非流式文本回答。当前每次只发送一个问题，模型之间不共享历史。

## 通过 Siri 提问

1. 在 Ollama 或 LM Studio 下点「本机自检」，确认模型可用，再点 **设为 Siri 模型**。
2. **临时签名预览包** 请点 **复制兼容命令**。在「快捷指令」里添加「请求输入」「运行 Shell 脚本」「显示结果」。将命令粘贴到第二步，输入传递选标准输入。
3. **带 Apple 开发团队签名的实验构建** 可尝试直接添加「询问本机模型」，以它代替脚本步骤。先手动运行，再用 Siri 唤起「问我的模型」。详见[设置和签名指南](docs/Shortcuts.md)。

绑定独立于菜单栏服务，换模型须重新绑定。动作只请求本机服务，不读取远程密钥，网络时限为 20 秒。Siri 听写及本机服务自身的联网行为由各自设置决定。旧版 `--ask` 命令仍可用。

**验收状态**　此前测试机曾发现原生动作，但执行时系统无法取得临时签名的开发团队标识。应用内直调和系统调度是两项不同的测试。macOS 27.3 及以上的原生执行、国行 Mac 语音、真实 LM Studio 均待[设备验收](docs/DeviceCheck.md)。本仓库尚未发布正式版。

## 预览包与验证

在 [GitHub Actions](https://github.com/haiwei971-ui/harvey-mac-ai/actions/workflows/macos.yml) 中选择通过的主分支推送记录，在 Artifacts 下查看构建产物。后缀为 `build-only` 的包只做了交叉构建与静态检查，未在目标系统上运行。后缀为 `preview` 的包还通过了符合最低系统要求的启动与本机推理测试。这两种产物均不代表 Siri 语音验收通过。需要登录 GitHub，构建产物保留 14 天。解开外层归档，在包含 `SHA256SUMS` 的目录中运行 `shasum -a 256 -c SHA256SUMS` 核对内层 ZIP。

预览包仅面向 Apple 芯片 Mac，采用临时签名，尚未通过 Developer ID 签名和 Apple 公证。若 macOS 阻止打开，请保留安全设置并按上面的步骤从源码构建。

CI 分别检查系统、SDK、包配置和可执行文件的最低系统版本。在符合条件的机器上，还会运行单元测试、中文输入、重定向拒绝与错误处理检查。手动重跑 `python3 scripts/smoke.py` 前请确保本机端口 11434 和 1234 空闲。该脚本会在这两个端口短暂运行模拟服务。

## 项目来源

交互思路受到 [SirilLM/siri-llm](https://github.com/SirilLM/siri-llm) 启发。本仓库使用独立编写的 Swift 实现，通过用户主动选择的入口调用模型，未引入上游代理脚本。项目与 Apple 及模型服务商无隶属关系。
