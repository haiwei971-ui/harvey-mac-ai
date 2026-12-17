# 让 Siri 运行「问我的模型」

这条快捷指令把用户输入交给本机运行的 Harvey Mac AI。你需要先启动 Ollama 或 LM Studio，并在对应服务中下载或加载模型。无需购买云端 API，也不依赖千问扩展。

## 1. 固定应用位置

按[项目说明](../README.md)构建后，把 `dist` 中的 `Harvey Mac AI.app` 放在个人的「应用程序」文件夹 `~/Applications`。下面的路径以这个位置为准。如果应用保存在其他目录，按实际位置修改路径。

在终端执行以下命令。将 `YOUR_MODEL_ID` 替换为实际模型标识，例如 `ollama list` 中 NAME 列显示的完整名称。使用 LM Studio 时将 `ollama` 换成 `lm-studio`。

```bash
printf '%s' '请用中文回复：连接成功' | \
  "$HOME/Applications/Harvey Mac AI.app/Contents/MacOS/HarveyMacAI" --ask ollama 'YOUR_MODEL_ID'
```

确认返回文本后再创建快捷指令。模型名和服务固定写在命令中，语音内容只从标准输入读取。

## 2. 创建三步快捷指令

在 Mac 的「快捷指令」中新建指令，命名为「问我的模型」。

1. 添加「请求输入」，类型选文本，提示设为「你想问什么？」。
2. 添加「运行 Shell 脚本」。输入选上一步的结果，传递输入选「至 stdin」或「作为标准输入」。仅放入下方命令，并替换模型标识。请勿把语音输入变量拼进脚本。
3. 添加「显示结果」，输入选脚本的输出。想听回答时，可改用「朗读文本」。

```bash
"$HOME/Applications/Harvey Mac AI.app/Contents/MacOS/HarveyMacAI" --ask ollama 'YOUR_MODEL_ID'
```

先在快捷指令中手动运行一次，确认正常后激活 Siri 并说「问我的模型」。等到提示再说问题。此操作会启动命名的快捷指令，其余 Siri 请求沿用系统行为。

## 3. 如果没有回答

| 现象 | 检查方法 |
| --- | --- |
| 找不到文件 | 确认应用位置、路径中的空格和双引号 |
| 脚本操作不可用 | 查看快捷指令的运行权限和设备管理限制。若设备禁止脚本，可直接用菜单栏 |
| 模型服务无响应 | 核对本机端口与模型名称，先在终端重试 |
| 菜单栏能访问远程服务，指令无法调用 | 命令行只支持 `ollama` 和 `lm-studio` |
| Siri 唤起失败 | 先确认快捷指令能手动执行，再检查 Siri 是否启用、语言及指令名称 |

Siri 和听写可能使用苹果的服务器。本机接口只限定 Harvey 发出的模型请求目标。敏感文本可直接在菜单栏输入，并先检查本机模型服务的联网设置。

参考 [Apple 的语音快捷指令说明](https://support.apple.com/zh-cn/guide/shortcuts-mac/apd07c25bb38/mac) 和 [Siri、听写与隐私](https://www.apple.com.cn/legal/privacy/data/zh-cn/ask-siri-dictation/)。
