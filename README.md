# Harvey Siri Lab 0.2.0 Beta 3 · Build 17

**Build 17 · [独立版原生偏好与还原](Lab/SESSION.md)**。独立版新增经本人确认的单次偏好切换和还原。仅处理系统记录中两项均未标记不可用、地区策略与用户缓存一致且均显示非大陆信号、偏好为千问、助手标志为关的情况。国行 27.3 实测中 ChatGPT 已被标记不可用，切换不会执行。若出现 Qwen Extension，请选 Not Now。

**原生接入尚未实现，暂不发布完整实验版。** 本分支只认可国行 Apple 芯片 Mac（macOS 27.3+）上由系统直接提供的 ChatGPT。系统设置必须能启用 ChatGPT 扩展，备忘录的系统创作框必须显示 Compose with ChatGPT，且两个入口都要返回真实结果。

[只读检查](Lab/READ-ONLY.md) · [系统接入条件](Lab/CONNECT.md) · [真机验收单](Lab/BETA.md) · [风险与还原](Lab/README.md) · [工程检查](https://github.com/haiwei971-ui/harvey-mac-ai/actions/workflows/siri-lab.yml?query=branch%3Aexperimental%2Fsiri-lab)

Build 12 加入可还原的系统提供方偏好实验。仅当两个入口仍显示千问、Siri 助手标志为关、原选择为千问、系统偏好中 ChatGPT 的不可用标志明确为假等条件都满足时才提供。macOS 可能忽略或重置该偏好。此操作不会赋予服务资格、同意条款或开启扩展。

Build 11 参考 MacOverseas 1.3.1，区分系统地区策略和当前用户缓存。最初的用户服务刷新仅处理缓存冲突。刷新不能改变服务地区或指定模型，未集成千问桥接。

Build 9 的独立调用方式不能满足上述条件，已从本分支的应用中移除。无需配置密钥、个人快捷指令或右键服务。工程测试通过不能证明系统已提供 ChatGPT。日常使用的 [Harvey Mac AI](https://github.com/haiwei971-ui/harvey-mac-ai/tree/main) 仍由主分支单独维护。
