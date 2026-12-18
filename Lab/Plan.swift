import Foundation

enum Region: String {
    case mainland = "CH/A", us = "LL/A", other = "其他区码", unknown = "未读到区码"

    init(_ value: String?) {
        let code = (value ?? "").prefix { $0 != "\0" }.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        switch code {
        case "CH/A", "CH": self = .mainland
        case "LL/A", "LL": self = .us
        case "": self = .unknown
        default: self = .other
        }
    }
}

enum Protection: String {
    case standard = "签名检查开启", limited = "内核扩展签名例外", unsafe = "保护范围异常", unknown = "配置未知"

    init(_ output: String) {
        let lines = output.lowercased().split(whereSeparator: \.isNewline).map {
            $0.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        }
        if lines.contains(where: { $0.hasPrefix("system integrity protection status: disabled") }) {
            self = .unsafe
        } else if lines.contains("kext signing: disabled") {
            let extra = lines.contains { $0.hasSuffix(": disabled") && $0 != "kext signing: disabled" && $0 != "apple internal: disabled" }
            self = extra ? .unsafe : .limited
        } else if lines.contains("kext signing: enabled") ||
                    lines.contains(where: { $0.hasPrefix("system integrity protection status: enabled") }) {
            self = .standard
        } else { self = .unknown }
    }
}

enum Readiness: String {
    case ready = "设备端模型就绪", off = "Apple 智能未开启", pending = "模型尚未就绪"
    case ineligible = "设备端模型不可用", unknown = "模型状态未知"
}

/// Only use negative hints. These undocumented inputs can disappear on update.
/// A positive GREYMATTER answer alone says nothing about the ChatGPT extension.
struct Eligibility: Equatable {
    var externalBoot = false
    var denied = false
    init(_ data: Data? = nil) {
        guard let data, data.count <= 2_097_152,
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let core = plist["OS_ELIGIBILITY_DOMAIN_GREYMATTER"] as? [String: Any],
              (core["os_eligibility_answer_t"] as? Int) == 2 else { return }
        denied = true
        let status = core["status"] as? [String: Any] ?? [:]
        externalBoot = status.contains {
            ($0.key == "EXTERNAL_BOOT_DRIVE" || $0.key == "OS_ELIGIBILITY_INPUT_EXTERNAL_BOOT_DRIVE") &&
            ($0.value as? Int) == 2
        }
    }
}

enum Observation: String, CaseIterable {
    case unchecked = "尚未查看", qwen = "只有千问", absent = "无扩展", pending = "ChatGPT 灰色"
    case available = "可设置 ChatGPT", enabled = "已开启 ChatGPT"
}

struct Acceptance: Equatable {
    var observed = Observation.unchecked {
        didSet { if oldValue != observed { siri = false; writing = false } }
    }
    var siri = false
    var writing = false
    var confirmed: Bool { observed == .enabled && siri && writing }
}

enum Change: String, Identifiable, CaseIterable {
    case install = "安装国行区码组件"
    case refresh = "刷新 Apple 智能资格"
    case locate = "应用美国定位与国家码"
    case restore = "恢复定位与国家码"
    case remove = "卸载区码组件与启动项"

    var id: Self { self }
    var rollback: Bool { self == .remove || self == .restore }
    var impact: String {
        switch self {
        case .install:
            return "安装第三方 RegionSpoof.kext 及开机加载项，尝试让系统读取 LL/A。涉及内核权限，可能影响启动、安全性及 iPhone / iPad 应用。请先完整备份。批准和重启需手动完成。"
        case .refresh:
            return "请系统重新计算资格。相关系统服务将重启，进行中的 Siri 请求或模型下载可能中断。"
        case .locate:
            return "备份并更改全机模拟定位，目标为美国 Apple Park。同时尝试锁定系统国家码为 US。影响地图、天气及其他依赖位置的服务。不会修改账户、代理或语言。"
        case .restore:
            return "使用本实验版保存的原始备份还原定位与国家码。后续由其他软件写入的变更可能被覆盖。操作后需重启核对。"
        case .remove:
            return "移除本实验版安装的扩展、加载脚本及开机加载项。重启后核对区码。启动安全性和 SIP 仍需由你在恢复模式中还原。"
        }
    }
}

struct Snapshot: Equatable {
    struct Version: Equatable {
        let majorVersion: Int
        let minorVersion: Int
        let patchVersion: Int
        static var running: Self {
            let os = ProcessInfo.processInfo.operatingSystemVersion
            return Self(majorVersion: os.majorVersion, minorVersion: os.minorVersion, patchVersion: os.patchVersion)
        }
    }
    var version = Version.running
    var region = Region.unknown
    var protection = Protection.unknown
    var readiness = Readiness.unknown
    var eligibility = Eligibility()
    var owned = false
    var installed = false
    var conflict = false
    var locationStore = false

    var supported: Bool { version.majorVersion > 27 || (version.majorVersion == 27 && version.minorVersion >= 3) }
    var versionText: String { "\(version.majorVersion).\(version.minorVersion).\(version.patchVersion)" }

    func allows(_ action: Change, observed: Observation) -> Bool {
        guard supported else { return false }
        if action == .restore { return locationStore }
        if action == .remove { return owned }
        guard !eligibility.externalBoot && !conflict && protection == .limited else { return false }
        guard observed == .absent || observed == .qwen else { return false }
        if action == .install { return region == .mainland && !installed && !owned }
        guard region == .us && installed && owned else { return false }
        return action == .refresh || action == .locate
    }

    func next(_ check: Acceptance) -> String {
        guard supported else { return "需要 macOS 27.3 或更高版本。" }
        switch check.observed {
        case .unchecked:
            return "先在系统设置的 Siri 页面查看「扩展」，再选择实际看到的选项。"
        case .enabled:
            if check.confirmed { return "你已确认 Siri 与系统写作工具均返回 ChatGPT 结果。" }
            return "请用下方两个示例验收。只在系统明确标明由 ChatGPT 提供结果时勾选。"
        case .available:
            return "在 Siri 中点 ChatGPT → 设置 → 启用。可选择不登录。完成后更新上方选择。"
        case .pending:
            return "保持供电和联网，等待 Apple 智能资源完成下载。若仍为灰色，请检查屏幕使用时间和服务可用地区。"
        case .qwen, .absent: break
        }
        if eligibility.externalBoot { return "系统提示外置启动盘限制。请从内置系统启动后复查，暂不安装。" }
        if conflict { return "存在其他工具的组件。请用原工具检查或还原，Harvey 不接管或覆盖。" }
        if owned && !installed { return "安装不完整。先使用下方卸载功能清理本实验版组件。" }
        if owned && region == .mainland {
            return "到「隐私与安全性」核对待批准的 RegionSpoof，批准后手动重启。若仍为 CH/A，请停止并检查或还原。"
        }
        if !owned && region != .mainland { return "未确认 CH/A，不安装区码组件。请核对账户地区、Siri 语言及 ChatGPT 服务可用性。" }
        if protection != .limited {
            return "当前安全策略不符合实验条件。请先阅读风险与恢复说明。Harvey 不会替你更改启动安全性或 SIP。"
        }
        if !owned { return "仅在已备份、了解内核扩展风险并决定继续时，单独确认安装。" }
        if region != .us { return "尚未读到 LL/A。重启后重新检测，勿反复安装。" }
        if readiness == .off { return "在 Siri 设置中启用 Apple 智能，然后等待设备端模型下载。" }
        if readiness == .pending { return "保持联网和供电，等待系统资源就绪后再查扩展。" }
        if eligibility.denied { return "系统资格仍未通过。请核对语言、账户地区和启动盘。必要时单独刷新资格。" }
        return "系统报告 LL/A。若仍只有千问，请先核对服务地区和账户。定位实验会影响全机，完成后重启并重新查看 Siri。"
    }

    func report(_ check: Acceptance) -> String {
        ["Harvey Siri Lab · macOS \(versionText)", "区码 \(region.rawValue) · \(protection.rawValue)",
         "\(readiness.rawValue) · 外置启动限制 \(eligibility.externalBoot ? "检测到" : "未检测到")",
         "本版安装记录 \(owned ? "有" : "无") · 区码文件 \(installed ? "存在" : "未检出")",
         "手动观察 · \(check.observed.rawValue)",
         "Siri \(check.siri ? "手动通过" : "未确认") · 写作工具 \(check.writing ? "手动通过" : "未确认")"].joined(separator: "\n")
    }
}
