# Harvey Siri Lab 0.2.0 Beta 3 · Build 14

**ChatGPT 已选中却被标记不可用？** [核对地区、访问限制和语言](Lab/WHY.md)。Build 14 分开显示地区策略和设备端模型各自报告的销售区信号。自动检查无法确认两个系统入口已接入 ChatGPT。

**原生接入尚未实现，暂不发布安装包。** 本分支只认可国行 Apple 芯片 Mac（macOS 27.3+）上由系统直接提供的 ChatGPT。系统设置必须能启用 ChatGPT 扩展，备忘录的系统创作框必须显示 Compose with ChatGPT，且两个入口都要返回真实结果。

[只读检查](Lab/READ-ONLY.md) · [系统接入条件](Lab/CONNECT.md) · [真机验收单](Lab/BETA.md) · [风险与还原](Lab/README.md) · [工程检查](https://github.com/haiwei971-ui/harvey-mac-ai/actions/workflows/siri-lab.yml?query=branch%3Aexperimental%2Fsiri-lab)

Build 12 加入可还原的系统提供方偏好实验。仅当两个入口仍显示千问、Siri 助手标志为关、原选择为千问、系统偏好中 ChatGPT 的不可用标志明确为假等条件都满足时才提供。macOS 可能忽略或重置该偏好。此操作不会赋予服务资格、同意条款或开启扩展。

Build 11 参考 MacOverseas 1.3.1，区分系统地区策略和当前用户缓存。只有两者出现特定冲突且看到了千问，才可单独确认刷新当前用户的智能服务。刷新不能改变服务地区或指定模型，未集成千问桥接。

Build 9 的独立调用方式不能满足上述条件，已从本分支的应用中移除。无需配置密钥、个人快捷指令或右键服务。工程测试通过不能证明系统已提供 ChatGPT。日常使用的 [Harvey Mac AI](https://github.com/haiwei971-ui/harvey-mac-ai/tree/main) 仍由主分支单独维护。
