# Harvey Mac AI

[![macOS build and tests](https://github.com/haiwei971-ui/harvey-mac-ai/actions/workflows/macos.yml/badge.svg?branch=main)](https://github.com/haiwei971-ui/harvey-mac-ai/actions/workflows/macos.yml)
**开发预览** · macOS 13+ · SwiftUI · [English](docs/English.md)

在 Mac 菜单栏向自己的模型提问。可以选用本机 Ollama、LM Studio，或手动配置支持 OpenAI Chat Completions 的 HTTPS 服务。在「快捷指令」中添加 **询问本机模型**，就能把回答交给下一步显示或朗读，无需编写 Shell 脚本。

应用面向包括国行 Mac 在内的用户。菜单栏功能不依赖 Apple 智能或千问扩展，无需更改系统地区、代理、证书信任或 SIP。原生动作只处理你明确交给它的问题。Siri 的默认回答和苹果原生写作工具保持原样。

[构建与运行](#构建与运行) · [国行 Mac 自检](docs/DeviceCheck.md) · [使用 Siri](docs/Shortcuts.md) · [立项与路线图](docs/Project.md) · [隐私边界](SECURITY.md)

## 构建与运行

应用最低部署目标为 macOS 13。源码构建需在支持完整 Xcode 16 或更新版本的 Mac 上进行。选好 Xcode 并完成首次启动，确保 `xcodebuild -version` 能显示版本。仅安装命令行工具无法生成系统所需的动作数据。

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
2. 打开「快捷指令」，新建指令并搜索 **询问本机模型**。输入一个问题，加上「显示结果」并运行。
3. 想用中文口令时，按[语音配置指南](docs/Shortcuts.md)将指令命名为「问我的模型」，用「请求输入」提供问题。

切换菜单栏服务不会改变 Siri 的选择。要停用绑定，点「解除绑定」。动作仅向本机服务发送当前问题，网络超时为 20 秒，不读取远程密钥。Siri 听写及本机服务自身的联网行为由各自设置决定。旧版 `--ask` 命令仍可用。

**验证范围**　Apple 芯片测试机已验证 Ollama 真实中文推理、停止服务后的错误处理和钥匙串隔离。LM Studio 已通过模拟接口测试。国行 Mac 的语音流程、真实 LM Studio、菜单栏交互及钥匙串授权仍需[实机验收](https://github.com/haiwei971-ui/harvey-mac-ai/issues/1)。

## 预览包与验证

在 [GitHub Actions](https://github.com/haiwei971-ui/harvey-mac-ai/actions/workflows/macos.yml) 中选择通过的主分支推送记录，在 Artifacts 下下载 `HarveyMacAI-arm64-preview`。需要登录 GitHub，构建产物保留 14 天。解开外层归档，在包含 `SHA256SUMS` 的目录中运行 `shasum -a 256 -c SHA256SUMS` 核对内层 ZIP。

预览包仅面向 Apple 芯片 Mac，采用临时签名，尚未通过 Developer ID 签名和 Apple 公证。若 macOS 阻止打开，请保留安全设置并按上面的步骤从源码构建。

CI 检查单元测试确实执行、应用打包、中文输入、重定向拒绝与错误处理。手动重跑 `python3 scripts/smoke.py` 前请确保本机端口 11434 和 1234 空闲。该脚本会在这两个端口短暂运行模拟服务。

## 项目来源

交互思路受到 [SirilLM/siri-llm](https://github.com/SirilLM/siri-llm) 启发。本仓库使用独立编写的 Swift 实现，通过用户主动选择的入口调用模型，未引入上游代理脚本。项目与 Apple 及模型服务商无隶属关系。
