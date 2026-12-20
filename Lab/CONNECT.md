# 在国行 Mac 上用 Siri 和选中文本提问

**Harvey Siri Lab 0.2.0 Beta 3 · Build 9 · Apple 芯片 · macOS 27.3+**

先确认你要使用哪个入口。Harvey 的独立动作无需更改 SIP、地区或定位，也无需启用千问。系统自带的 ChatGPT 扩展仍由 macOS 决定是否提供。

| 入口 | 如何启动 | 提供方 |
| --- | --- | --- |
| Apple 自带的 Siri 和写作工具 | 系统设置中启用 ChatGPT，选中文本后打开系统「创作」 | 以 Apple 显示的名称和实际回答来源为准 |
| Harvey 的 Siri 动作 | 运行 Ask Harvey GPT 或 Write with Harvey GPT | 你显式连接的指令或 OpenAI API |
| Harvey 的选区服务 | 右键 → Services（服务）→ Harvey GPT | 与 Harvey 的 Siri 动作使用同一连接 |

若系统创作框仍写着 **Compose with Qwen**，系统入口仍指向千问。Harvey 不替换该弹窗，也不会拦截千问流量。Apple 对[千问的适用条件](https://support.apple.com/zh-cn/guide/mac-help/iph0193a9d54/mac)及[ChatGPT 的可用地区](https://support.apple.com/guide/mac-help/turn-on-chatgpt-mchlfc5cf131/mac)有单独说明。

## 准备

下载本分支通过测试的构建包，核验 SHA256SUMS 后解压内层 ZIP。退出旧版，将完整应用移到「应用程序」文件夹并打开一次。当前为临时签名的测试构建，未做 Apple 公证。若系统阻止运行，请停止并核对来源。运行独立功能无需进入「系统实验」。

打开主窗口右上角的「提问与写作」（⌘2），任选下列一种连接方式。切换前先保留结果并断开旧连接。仅在服务支持的地区及账户上使用。

### A · 通过 ChatGPT App 的动作

只有本机「快捷指令」中能找到 **ChatGPT App** 提供的 Ask ChatGPT 动作时才使用此方式。Harvey 无法从指令名称推断内部动作或账号。先自行检查，不要导入来源不明的快捷指令。

1. 新建一条个人快捷指令，命名为 **Harvey ChatGPT**。避免重名。
2. 将指令设置为接收文本。输入为空时选择「请求输入」，类型选文本，方便直接用 Siri 唤起。
3. 添加 ChatGPT App 的 Ask ChatGPT，参数选「快捷指令输入」。若能选择会话，建议每次新建。最后使用「停止并输出」返回上一步的回答文本。不要选系统的通用「使用模型」或 Harvey 自己的动作，以免使用其他提供方或循环调用。
4. 用虚构问题手动运行一次，确认能拿到文本。回到 Harvey 点「绑定 Harvey ChatGPT」。应用会在本机查询快捷指令清单，仅保存该条指令的标识，不运行它。重命名、删除、重建或产生同名项后，原绑定会停止工作。
5. 先通过 Harvey 预览并确认一次，再试用 Siri 说出「Harvey ChatGPT」。直接唤起你的快捷指令时，数据处理与确认步骤由该指令控制，不经过 Harvey。

**原地编辑同一条指令时标识可能保持不变。** 修改后请重新检查动作和目的地。Harvey 无法验证其内部内容。系统执行服务可能有权限提示、同步延迟和时限。若找不到 ChatGPT 动作，请勿把千问动作改名冒充。

### B · 直接使用 OpenAI API

在「OpenAI API」中输入自己的 [API 密钥](https://platform.openai.com/api-keys)，点「保存到钥匙串」。只在本机输入，勿把密钥发到聊天、截图、脚本或 GitHub。保存本身不发请求。API 费用与 ChatGPT 订阅分开，使用的是 GPT 模型，无法读取你的 ChatGPT 会话。

只访问固定的 https://api.openai.com/v1/chat/completions ，请求 gpt-5.4-mini，单轮发送，关闭请求存储选项。密钥存于当前 Mac 的独立钥匙串项目。拒绝重定向，不会遇错改用其他服务。断开 API 连接会清除本应用的绑定和密钥。有关数据处理参见 [OpenAI API 数据控制](https://developers.openai.com/api/docs/guides/your-data)。

## 运行和验收

- **Siri**　先在快捷指令的动作库搜索 Ask Harvey GPT 或「询问 Harvey GPT」，添加到新指令。把问题设为「每次询问」，接「显示结果」，命名为「问哈维」。手动运行一次，再对 Siri 说「问哈维」。英文也可试 “Ask Harvey Siri Lab”。动作要求解锁和确认，系统可能限制临时签名 App 的动作发现或执行。若动作不可见，方式 A 的个人指令仍可独立测试。
- **用 Siri 写作**　新建快捷指令，添加 Write with Harvey GPT 或「用 Harvey GPT 写作」。选择创作、润色、摘要或翻译，原文设为「每次询问」，后接「显示结果」。命名为「哈维写作」，首次手动确认后再用 Siri 唤起。也可试说 “Write with Harvey Siri Lab”。若用于处理选区，请让快捷指令接收文本，并把原文设为「快捷指令输入」。请在确认之前核对输入，动作会返回文本给下一步。
- **右键写作**　在备忘录选中「明天下午三点开会，请给同事写一封简短邀请函」，右键选择 Services → Harvey GPT → Compose。也可从当前 App 的「服务」菜单打开。检查原文及要求，点「预览发送」，核对目的地和完整问题。取消时不发送。得到结果后确认时间，再复制粘贴。原文不会被自动替换。若服务未出现，在「系统设置 → 键盘 → 键盘快捷键 → 服务」检查是否启用。部分应用不支持服务。
- **系统原生验收**　从「打开 Siri 设置」查看系统扩展。仅当系统显示 ChatGPT 时，按 [OpenAI 设置说明](https://help.openai.com/en/articles/10269382-setting-up-chatgpt-with-apple-intelligence) 启用。可打开「系统写作面板」查看 macOS 实际提供的 Compose。选择 ChatGPT 后还要取得标明来源的真实结果才能勾选。Harvey 的独立结果不会写入这两项验收。

仅发送你愿意共享的文本。超时或取消只能停止本机等待，不能保证撤销已经发出的请求。关闭「提问与写作」会清空本窗口内容。其他 App 和系统剪贴板中已有的副本不受影响。
