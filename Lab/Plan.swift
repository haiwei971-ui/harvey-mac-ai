import Foundation

enum Edition {
    static let display = "0.2.0 Beta 3"
    static let build = "18"
}

enum NoticeKind { case info, warning, failure, cancelled }
struct Notice: Equatable {
    let kind: NoticeKind
    let text: String
    init(_ kind: NoticeKind, _ text: String) { self.kind = kind; self.text = text }
}

enum Region: String {
    case mainland = "CH/A", us = "LL/A", other = "其他区码", unknown = "未读到区码"

    init(_ value: String?) {
        let code = (value ?? "").prefix { $0 != "\0" }.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        switch code {
        case "CH/A", "CH": self = .mainland
        case "LL/A", "LL": self = .us
        default:
            // Avoid treating malformed reads as evidence of a non-CH/A device.
            self = code.range(of: #"^[A-Z]{1,3}/A$"#, options: .regularExpression) == nil ? .unknown : .other
        }
    }
}

enum Protection: String {
    case standard = "SIP 已开启", limited = "内核扩展签名例外", unsafe = "保护范围异常", unknown = "配置未知"

    init(_ output: String) {
        let lines = output.lowercased().split(whereSeparator: \.isNewline).map {
            $0.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        }
        let summary = lines.filter { $0.hasPrefix("system integrity protection status:") }
        guard summary.count == 1, let title = summary.first else { self = .unknown; return }
        if title.hasPrefix("system integrity protection status: disabled") {
            self = .unsafe
        } else if lines.contains("kext signing: disabled") {
            let extra = lines.contains { $0.hasSuffix(": disabled") && $0 != "kext signing: disabled" && $0 != "apple internal: disabled" }
            guard !extra else { self = .unsafe; return }
            guard title.contains("custom configuration"), lines.contains("filesystem protections: enabled"),
                  !lines.contains("apple internal: enabled"),
                  lines.filter({ $0.hasPrefix("kext signing:") }).count == 1 else {
                self = .unknown; return
            }
            self = .limited
        } else if title.hasPrefix("system integrity protection status: enabled") {
            self = .standard
        } else { self = .unknown }
    }
}

enum Readiness: String {
    case ready = "可供应用使用", off = "系统报告未启用", pending = "模型尚未就绪"
    case ineligible = "应用无法使用", unknown = "模型状态未知"

    var reason: String {
        switch self {
        case .ready: return "available"
        case .off: return "appleIntelligenceNotEnabled"
        case .pending: return "modelNotReady"
        case .ineligible: return "deviceNotEligible"
        case .unknown: return "unknown"
        }
    }
}

// AppKit describes platform support only. Keep this out of authorization snapshots.
enum WritingSupport: String, CaseIterable {
    case unknown = "未检测", supported = "支持此功能", unsupported = "未报告支持"
}

enum Proofread: String, CaseIterable {
    case untested = "尚未测试", works = "返回结果", tooShort = "提示选区过短", failed = "灰色或其他报错", missing = "没有此选项"

    static let sample = "Yesterday our team meet at the library to plan a small event for next weekend. We was hoping to invite several friends, but nobody have confirmed the time yet. Please check the schedule and let me know if there is any changes before Friday."

    var guidance: String {
        switch self {
        case .untested: return "把测试段落粘贴到新备忘录的正文，选中整段，右键选择「写作工具 → 校对」（Proofread）。"
        case .tooShort: return "“Try a longer selection” 表示选区过短，尚无测试结论。请选中整段正文再试，避免只选标题。"
        case .works: return "系统校对已返回结果。创作使用的扩展需单独核对。"
        case .failed, .missing: return "核对设备和 Siri 的语言、储存空间及屏幕使用时间限制。仅凭校对失败无法判断原因。"
        }
    }
}

enum ComposeProvider: String, CaseIterable {
    case unchecked = "尚未查看创作", qwen = "Qwen（千问）", chatGPT = "ChatGPT", unknown = "未标明提供方", absent = "没有创作入口"
    case writeWithSiri = "Write with Siri"

    var hint: String {
        switch self {
        case .unchecked: return "在备忘录打开「写作工具 → 创作」（Compose…），核对顶部的提供方名称。"
        case .qwen: return "创作入口显示千问（Compose with Qwen）。校对成功也不能通过 ChatGPT 验收。"
        case .chatGPT: return "仅在系统创作框直接显示 ChatGPT（Compose with ChatGPT）时选择此项。还需核对生成结果。"
        case .writeWithSiri: return "这是 Siri AI 的写作面板。若备忘录中没有单独标明 Compose with ChatGPT 的创作框，系统创作这一项保持未通过。"
        case .unknown, .absent: return "暂时无法确认创作提供方。仅凭菜单或校对结果无法判断。"
        }
    }
}

// These values are hints, never evidence of the identity of the system provider.
enum RegionalPolicy: String {
    case mainland = "存在大陆策略信号"
    case other = "符合非大陆策略特征"
    case regional = "仅有设备端模型的地区限制线索"
    case unknown = "无法判断地区策略"
}

enum SessionRegion: String {
    case mainland = "大陆", other = "其他地区", unknown = "未知"

    init(_ raw: String?) {
        switch raw?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() {
        case "CN", "CH", "CHINA", "CN_MAINLAND", "MAINLAND_CHINA", "MAINLANDCHINA": self = .mainland
        case "ROW": self = .other
        default: self = .unknown
        }
    }
}

/// These undocumented inputs can disappear on update. A GREYMATTER answer
/// alone says nothing about the ChatGPT extension.
struct Eligibility: Equatable {
    enum Language: String {
        case unknown = "未确认", mismatch = "设备与 Siri 语言不匹配", device = "设备语言受限"
        case siri = "Siri 语言受限", both = "设备和 Siri 语言均受限", matched = "系统记录显示语言匹配"
        var needsReview: Bool { self != .matched && self != .unknown }
    }
    enum Input: String, CaseIterable {
        case device = "设备销售区", account = "账单地区", location = "所在地"
        var key: String {
            switch self {
            case .device: return "DEVICE_REGION_CODE"
            case .account: return "COUNTRY_BILLING"
            case .location: return "COUNTRY_LOCATION"
            }
        }
    }
    var readable = false
    var externalBoot = false
    var denied = false
    var policy = RegionalPolicy.unknown
    var language = Language.unknown
    // A regional input may belong exclusively to Foundation Models, even when
    // a separate labeling or regional signal is present on the same machine.
    var policyInputs = [Input]()
    var modelInputs = [Input]()
    var inputSummary: String {
        var parts = [String]()
        if !policyInputs.isEmpty { parts.append("地区策略输入 " + policyInputs.map(\.rawValue).joined(separator: "、")) }
        if !modelInputs.isEmpty { parts.append("设备端模型输入 " + modelInputs.map(\.rawValue).joined(separator: "、")) }
        return parts.isEmpty ? "未确认具体地区因素" : parts.joined(separator: " · ")
    }
    var hint: String {
        if externalBoot { return "提示外置启动限制" }
        if denied { return "提示资格受限" }
        return readable ? "未见拒绝标记，资格未确认" : "无法读取或识别"
    }
    init(_ data: Data? = nil) {
        guard let data, data.count <= 2_097_152,
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else { return }
        func code(_ value: Any?) -> Int? {
            guard let n = value as? NSNumber, ["s", "i", "l", "q"].contains(String(cString: n.objCType)),
                  [2, 3, 4].contains(n.intValue), n == NSNumber(value: n.intValue) else { return nil }
            return n.intValue
        }
        func domain(_ suffix: String) -> [String: Any]? {
            plist["OS_ELIGIBILITY_DOMAIN_" + suffix] as? [String: Any]
        }
        func result(_ suffix: String) -> Int? {
            code(domain(suffix)?["os_eligibility_answer_t"])
        }
        func signal(_ domainName: String, _ key: String) -> Int? {
            let status = domain(domainName)?["status"] as? [String: Any]
            return code(status?["OS_ELIGIBILITY_INPUT_" + key])
        }
        let core = "GREYMATTER"
        let answer = result(core)
        readable = answer == 2 || answer == 4
        denied = answer == 2
        let status = domain(core)?["status"] as? [String: Any]
        externalBoot = signal(core, "EXTERNAL_BOOT_DRIVE") == 2 || code(status?["EXTERNAL_BOOT_DRIVE"]) == 2
        let match = signal(core, "DEVICE_AND_SIRI_LANGUAGE_MATCH")
        let device = signal(core, "DEVICE_LANGUAGE")
        let siri = signal(core, "SIRI_LANGUAGE")
        if match == 2 { language = .mismatch }
        else if device == 2 && siri == 2 { language = .both }
        else if device == 2 { language = .device }
        else if siri == 2 { language = .siri }
        else if match == 3 && device == 3 && siri == 3 { language = .matched }

        // The domains test different conditions. Only use the input for the matching
        // answer. A Foundation Models rejection does not identify the Siri provider.
        let regional = result("BEMBIDION")
        let labels = result("AI_LABELING")
        let models = result("FOUNDATION_MODELS")
        policyInputs = Input.allCases.filter { regional == 4 && signal("BEMBIDION", $0.key) == 3 }
        modelInputs = Input.allCases.filter { models == 2 && signal("FOUNDATION_MODELS", $0.key) == 2 }
        if regional == 4 || labels == 4 {
            policy = .mainland
        } else if !modelInputs.isEmpty {
            policy = .regional
        } else if answer == 4, regional == 2, models == 4,
                  plist["OS_ELIGIBILITY_DOMAIN_AI_LABELING"] == nil || labels == 2 {
            // Missing data alone must never be interpreted as a policy transition.
            policy = .other
        }
    }
}

enum Observation: String, CaseIterable {
    case unchecked = "尚未查看", qwen = "只有千问", absent = "无扩展", pending = "ChatGPT 灰色"
    case available = "可设置 ChatGPT", enabled = "已开启 ChatGPT"
    var missingChatGPT: Bool { self == .qwen || self == .absent }
}

enum NativeVerdict: String {
    case unchecked = "待查看系统入口"
    case bothQwen = "未通过 · Siri 和创作均显示千问"
    case siriMissing = "未通过 · Siri 未提供 ChatGPT"
    case siriDisabled = "待开启系统 ChatGPT 扩展"
    case composePending = "Siri 已开启 ChatGPT · 待核对系统创作"
    case composeMissing = "未通过 · 系统创作未显示 ChatGPT"
    case resultsPending = "两个入口均显示 ChatGPT · 待核对实际结果"
    case confirmed = "手动通过 · Siri 和系统创作均已返回 ChatGPT 结果"
}

struct Acceptance: Equatable {
    var observed = Observation.unchecked {
        didSet {
            if oldValue != observed {
                siri = false
                writing = false
                proofread = .untested
                composer = .unchecked
            }
        }
    }
    var proofread = Proofread.untested
    var composer = ComposeProvider.unchecked {
        didSet { if oldValue != composer { writing = false } }
    }
    var siri = false
    var writing = false
    var canVerifyWriting: Bool { observed == .enabled && composer == .chatGPT }
    var verifiedWriting: Bool { canVerifyWriting && writing }
    var verdict: NativeVerdict {
        if observed == .qwen && composer == .qwen { return .bothQwen }
        if observed.missingChatGPT { return .siriMissing }
        if [.qwen, .absent, .unknown, .writeWithSiri].contains(composer) { return .composeMissing }
        if observed == .available || observed == .pending { return .siriDisabled }
        if observed == .enabled && composer == .unchecked { return .composePending }
        guard canVerifyWriting else { return .unchecked }
        return siri && verifiedWriting ? .confirmed : .resultsPending
    }
    var confirmed: Bool { verdict == .confirmed }
}

// A service reload can only reconcile an eligible, non-mainland configuration.
enum SessionReason {
    case cachedRegion, changedProvider

    var title: String {
        switch self {
        case .cachedRegion: return "用户缓存仍指向大陆"
        case .changedProvider: return "让系统重新载入提供方"
        }
    }

    var detail: String {
        switch self {
        case .cachedRegion: return "地区记录与用户缓存不一致。可以请求当前用户的智能服务重新读取配置。"
        case .changedProvider: return "系统记录已选择 ChatGPT，界面仍显示千问。刷新后需重新打开系统创作框。"
        }
    }
}

extension Notice {
    func afterReload(from original: Snapshot, to fresh: Snapshot) -> Notice {
        guard kind == .info else { return self }
        if fresh.partner.restricted || fresh.partner.access.stop || fresh.eligibility.denied {
            return Notice(.warning, "刷新后系统仍有限制。请勿重复刷新，保留当前设置。")
        }
        if fresh.partner.chatGPT == .blocked {
            return Notice(.warning, "已请求重新载入，ChatGPT 仍标为不可用。请勿重复刷新，系统尚未提供接入。")
        }
        if original.partner.selection == .chatGPT {
            guard fresh.partner.selection == .chatGPT, fresh.partner.chatGPT == .notBlocked else {
                return Notice(.warning, "刷新后无法确认 ChatGPT 的选择和可用性。未更改偏好，请直接核对系统入口。")
            }
            if original.partner.chatGPT == .blocked {
                return Notice(.info, "ChatGPT 不可用标记已消失。请重新打开 Siri 设置，完成系统设置后再到备忘录核对 Compose。尚未验证接入。")
            }
        }
        return verified(after: .reloadSession, snapshot: fresh)
    }

    func verified(after action: Change, snapshot: Snapshot) -> Notice {
        guard kind == .info else { return self }
        switch action {
        case .chooseChatGPT:
            guard snapshot.partner.selection == .chatGPT, snapshot.partner.backup == .qwen,
                  snapshot.partner.enabled == false, snapshot.partner.chatGPTUnavailable == false,
                  !snapshot.partner.restricted else {
                return Notice(.warning, "复查时未能确认偏好及还原记录。请重新检测，暂勿开启扩展。")
            }
            return self
        case .restorePartner, .clearPartnerBackup:
            guard snapshot.partner.selection == .qwen, snapshot.partner.backup == .none else {
                return Notice(.warning, "复查时原偏好或还原记录已变化，请重新检测。")
            }
            return self
        case .reloadSession:
            if snapshot.sessionRegion == .mainland {
                return Notice(.warning, "已请求刷新，但缓存仍指向大陆。请勿连续刷新。保存工作后可手动重启，再核对两个系统入口。")
            }
            if snapshot.sessionRegion == .unknown {
                return Notice(.warning, "刷新后无法确认用户缓存的地区。请勿重复刷新，直接核对两个系统入口。")
            }
            if snapshot.partner.chatGPT == .blocked {
                return Notice(.warning, "用户缓存已变化，ChatGPT 仍标为不可用。请勿重复刷新。")
            }
            return Notice(.info, "已请求刷新。请重新打开 Siri 设置和备忘录的创作面板，分别核对提供方。尚未验证 ChatGPT。")
        case .remove where snapshot.owned || snapshot.installed || snapshot.startupFiles || snapshot.inventoryUnknown || snapshot.conflict:
            return Notice(.failure, "未能确认卸载完整。请保留本版安装包，先复查系统文件。")
        case .install where !snapshot.completeInstall || snapshot.inventoryUnknown:
            return Notice(.failure, "安装记录不完整。请保留备份，在还原区核对残留。")
        case .locate where !snapshot.locationStore:
            return Notice(.warning, "定位备份目录不可读。请保留现有文件，暂停其他操作。")
        default: return self
        }
    }
}

enum Change: String, Identifiable, CaseIterable {
    case chooseChatGPT = "尝试选择系统 ChatGPT"
    case restorePartner = "还原千问偏好"
    case clearPartnerBackup = "清除偏好还原记录"
    case reloadSession = "刷新当前用户的智能服务"
    case install = "安装国行区码组件"
    case refresh = "刷新 Apple 智能资格"
    case locate = "应用美国定位与国家码"
    case restore = "恢复定位与国家码"
    case remove = "卸载区码组件与启动项"

    var id: Self { self }
    var partnerChange: Bool { [.chooseChatGPT, .restorePartner, .clearPartnerBackup].contains(self) }
    var impact: String {
        switch self {
        case .chooseChatGPT:
            return "将当前用户的系统提供方偏好从千问改为 ChatGPT，先保存原选择。此偏好未经 Apple 公开支持，可能无效或被系统重置。不打开扩展，不发送内容。请先退出系统设置。"
        case .restorePartner:
            return "把当前用户的提供方偏好从 ChatGPT 改回千问。还原不会开启扩展，也不会修改登录状态。请先退出系统设置。"
        case .clearPartnerBackup:
            return "当前选择已是千问。仅删除 Harvey 保存的原选择记录，不改系统提供方。"
        case .reloadSession:
            return "只重启当前用户的 Apple 智能生成服务。正在进行的 Siri 请求或写作任务可能中断，请先保存工作。系统将自行决定可用的扩展，刷新不能更改地区资格。"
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
    var partner = Partner()
    var sessionRegion = SessionRegion.unknown
    var sessionMismatch: Bool { eligibility.policy == .other && sessionRegion == .mainland }
    var canReviewSettings: Bool {
        supported && !partner.restricted && !partner.access.stop &&
            !eligibility.language.needsReview && !eligibility.externalBoot
    }
    // On CH/A 27.3 the "setUpChatGPT" link launched Qwen onboarding.
    // Offer the shortcut only for an already visible, unblocked ChatGPT row.
    func canOpenSetup(_ observation: Observation) -> Bool {
        canReviewSettings && observation == .available && partner.chatGPT == .notBlocked &&
            !eligibility.denied && eligibility.policy != .mainland && !sessionMismatch
    }
    func setupGuidance(_ observation: Observation) -> String {
        if observation == .pending { return "ChatGPT 已列出但不可用。请核对系统限制和当前服务地区，勿重复刷新。" }
        if observation == .qwen {
            return "若出现 Qwen works with Mac and Siri，请选 Not Now。该授权同时涉及 Siri 和写作工具。系统没有列出 ChatGPT 时，请勿点 Next、刷新服务或重写偏好。"
        }
        return "当前系统没有列出 ChatGPT 扩展。请向 Apple 核实这台 Mac 的服务资格，无需更改账户或启动安全性。"
    }
    var setupHold: String {
        if !supported { return "需要 macOS 27.3 或更高版本。" }
        if eligibility.externalBoot { return "系统提示启动盘条件未满足。请核对 Apple 智能的系统要求。" }
        if eligibility.language.needsReview { return "请核对系统语言与 Siri 的语言是否匹配。" }
        if partner.access.denied { return "屏幕时间或管理设置限制了智能扩展或写作工具。" }
        return "扩展偏好受管理，或系统限制无法确认。请先核对管理策略。"
    }
    func reloadReason(_ observed: Observation, _ composer: ComposeProvider) -> SessionReason? {
        #if !SESSION_TRIAL
        guard regionAssetsOK && locationAssetsOK else { return nil }
        #endif
        guard supported, machineCaution == nil, !partner.restricted, !partner.access.stop,
              !eligibility.denied, !eligibility.language.needsReview, composer != .writeWithSiri,
              protection == .standard || protection == .limited else { return nil }
        if sessionMismatch && regionOutsideMainland && eligibility.readable && readiness == .ready &&
            ((observed == .qwen && composer != .chatGPT) || (observed == .enabled && composer == .qwen)) {
            return .cachedRegion
        }
        guard composer == .qwen, partner.selection == .chatGPT,
              readiness == .ready || readiness == .ineligible else { return nil }
        if regionOutsideMainland, eligibility.readable, eligibility.policy == .other,
           partner.chatGPT == .notBlocked, partner.enabled != nil, partner.backup != .invalid,
           observed == .enabled || observed == .qwen {
            return .changedProvider
        }
        return nil
    }
    var regionOutsideMainland: Bool { region == .us || region == .other }
    var providerHint: String {
        if sessionMismatch && !regionOutsideMainland {
            return region.rawValue + " · 地区策略与缓存不一致，无法确认是缓存滞后"
        }
        if sessionMismatch { return "地区策略与用户缓存不一致，缓存仍指向大陆" }
        return eligibility.policy.rawValue + " · " + eligibility.inputSummary + " · 用户缓存 " + sessionRegion.rawValue
    }
    var owned = false
    var installed = false
    var conflict = false
    var locationStore = false
    var startupFiles = false
    var inventoryUnknown = false
    var regionAssetsOK = false
    var locationAssetsOK = false
    var completeInstall: Bool { owned && installed && startupFiles }
    var ownershipLabel: String {
        if conflict { return "存在其他安装" }
        if inventoryUnknown { return "记录异常或不可读" }
        if completeInstall { return "本版组件已写入" }
        return owned ? "安装不完整" : "未检出安装"
    }

    var supported: Bool { version.majorVersion > 27 || (version.majorVersion == 27 && version.minorVersion >= 3) }
    var versionText: String { "\(version.majorVersion).\(version.minorVersion).\(version.patchVersion)" }

    func allows(_ action: Change, observed: Observation, composer: ComposeProvider = .unchecked) -> Bool {
        guard supported else { return false }
        // A damaged component cannot strand recovery of the other component.
        if action == .restore { return locationStore && locationAssetsOK }
        if action == .remove { return owned && regionAssetsOK }
        if action == .restorePartner { return partner.canRestore }
        if action == .clearPartnerBackup { return partner.backup == .qwen && partner.selection == .qwen }
        guard !eligibility.language.needsReview, composer != .writeWithSiri else { return false }
        if action == .chooseChatGPT {
            // A local Foundation Models error does not establish partner eligibility.
            return observed == .qwen && composer == .qwen && partner.canChoose &&
                eligibility.policy != .mainland && !sessionMismatch && !eligibility.externalBoot && !eligibility.denied &&
                !conflict && !inventoryUnknown && (protection == .standard || protection == .limited)
        }
        guard !partner.restricted else { return false }
        if action == .reloadSession {
            return reloadReason(observed, composer) != nil
        }
        guard !sessionMismatch, composer != .chatGPT, partner.backup == .none,
              partner.chatGPTUnavailable != false else { return false }
        guard !eligibility.externalBoot, !conflict, !inventoryUnknown, regionAssetsOK,
              readiness != .off, readiness != .pending, protection == .limited,
              observed == .absent || observed == .qwen else { return false }
        if action == .install { return region == .mainland && !installed && !owned && !startupFiles }
        guard region == .us && completeInstall else { return false }
        return action == .refresh || (action == .locate && locationAssetsOK && !eligibility.denied)
    }

    var caution: String? {
        if !regionAssetsOK || !locationAssetsOK {
            return "应用组件校验失败。请重新获取完整安装包。完好的组件仍可单独还原。"
        }
        return machineCaution
    }

    var machineCaution: String? {
        if inventoryUnknown { return "部分安装记录无法核实。请先核对本机文件，不要重复安装。" }
        if conflict { return "检测到其他工具的组件。请用原工具检查或还原，Harvey 不会接管。" }
        if owned && !completeInstall { return "安装不完整。请在「还原」中检查并清理本版残留。" }
        if eligibility.externalBoot { return "系统提示外置启动盘限制。请从内置系统启动后复查。" }
        return nil
    }

    func offersExperiment(_ observed: Observation, composer: ComposeProvider = .unchecked) -> Bool {
        [Change.install, .refresh, .locate].contains { allows($0, observed: observed, composer: composer) }
    }

    enum Review { case restrictions, language, serviceRegion }
    func review(_ check: Acceptance) -> Review? {
        guard supported, check.observed != .enabled, check.observed != .available,
              check.composer != .chatGPT, check.composer != .writeWithSiri, caution == nil else { return nil }
        if partner.access.denied { return .restrictions }
        if eligibility.language.needsReview { return .language }
        guard !partner.restricted, partner.chatGPT == .blocked,
              partner.qwen == .notBlocked, !sessionMismatch else { return nil }
        return .serviceRegion
    }

    var regionExplanation: String {
        if eligibility.policyInputs.contains(.device) && region == .mainland {
            return "地区策略中的设备销售区信号与 CH/A 一致。未读到 ChatGPT 的具体拒绝原因。"
        }
        if !eligibility.policyInputs.contains(.device) && eligibility.modelInputs.contains(.device) {
            return "仅设备端模型记录列出设备销售区。无法据此确定 ChatGPT 为什么不可用。"
        }
        if region == .mainland {
            return "Apple 将大陆购买列为千问适用条件。CH/A 不能单独解释 ChatGPT 不可用，还需核对服务地区。"
        }
        return "当前记录只有千问未标记不可用。请核对 ChatGPT 服务地区及系统限制。"
    }

    func next(_ check: Acceptance) -> String {
        guard supported else { return "需要 macOS 27.3 或更高版本。" }
        if check.composer == .writeWithSiri { return check.composer.hint }
        if let reason = reloadReason(check.observed, check.composer) {
            return reason.detail
        }
        switch review(check) {
        case .restrictions:
            let remedy = partner.access.managed ? "请联系设备管理员核对策略。" : "请在「屏幕时间 → 内容与隐私 → 智能与 Siri」核对这两项。"
            return partner.access.summary + "。" + remedy + "允许访问仍需满足服务地区条件。"
        case .language:
            return eligibility.language.rawValue + "。请让系统和 Siri 使用同一种受支持的语言，等待语言资源下载后重新检测。"
        case .serviceRegion:
            let detail = partner.selectionConflict ?? "系统记录将 ChatGPT 标为不可用。"
            return detail + regionExplanation + (check.observed == .qwen ? "若出现千问授权，请选 Not Now。" : "")
        case nil: break
        }
        switch check.observed {
        case .unchecked:
            if let conflict = partner.selectionConflict { return conflict }
            return "若扩展列表只有 Qwen，即使显示 Off，也请选择「只有千问」。"
        case .enabled:
            if check.confirmed { return "你已确认 Siri 与系统写作工具均返回 ChatGPT 结果。" }
            return "请用下方两个示例验收。只在系统明确标明由 ChatGPT 提供结果时勾选。"
        case .available:
            return "在 Siri 中选择 ChatGPT → 设置。使用 Siri AI 时先点「设置扩展」（Set Up Extensions），选择 ChatGPT 并开启。可选择不登录。"
        case .pending:
            return "灰色表示入口存在，尚不能确认原因。请检查屏幕使用时间、资源下载和服务可用地区。"
        case .qwen, .absent: break
        }
        if let caution { return caution }
        if check.composer == .chatGPT {
            return "两个系统入口显示不一致。请重新打开 Siri 设置核对扩展，本次不更改系统配置。"
        }
        if partner.restricted {
            return "检测到受管理或受限的偏好，已暂停切换。请在系统设置中核对智能扩展和写作工具限制。"
        }
        if sessionMismatch && !regionOutsideMainland { return providerHint + "。暂停刷新，先核对系统扩展。" }
        if let conflict = partner.selectionConflict { return conflict }
        if partner.backup != .none {
            return "请重新打开 Siri 设置核对扩展。偏好记录不代表系统已经启用 ChatGPT。"
        }
        if sessionMismatch {
            return "系统地区资格与用户缓存的线索不一致。请先核对系统扩展，暂停新的区码和定位操作。"
        }
        if partner.chatGPTUnavailable == false {
            if eligibility.policy == .mainland {
                return "扩展记录与大陆策略信号需要分别核对。请在 Siri 设置确认可选扩展，暂停写入偏好。"
            }
            if allows(.chooseChatGPT, observed: check.observed, composer: check.composer) {
                return "两个入口均显示千问。系统偏好仍选中千问，ChatGPT 未标记为不可用，可单独确认尝试切换偏好。"
            }
            if check.observed == .qwen && partner.canChoose && check.composer == .unchecked {
                return "请核对备忘录的 Compose 提供方。如果两处都显示千问，可检查是否适合切换偏好。"
            }
            return "系统记录中有 ChatGPT。请到 Siri 设置核对实际入口。Siri 助手标志为开或未知时不会切换偏好。"
        }
        if partner.chatGPTUnavailable == true && protection == .standard {
            return "系统记录将 ChatGPT 标为不可用，不能通过切换偏好开启。请以系统入口为准。"
        }
        if eligibility.policy == .mainland && protection == .standard && check.observed == .qwen {
            return "系统地区策略与当前千问入口一致。刷新缓存不能切换提供方，无需重复校对或启用千问。"
        }
        if readiness == .off { return "系统模型接口报告未启用。请核对系统设置中的 Apple 智能状态，再重新检测。" }
        if readiness == .pending { return "模型尚未就绪，请保持联网和供电，待下载完成再检测。" }
        if owned && region == .mainland {
            return "到「隐私与安全性」核对待批准的 RegionSpoof，批准后手动重启。若仍为 CH/A，请停止并检查或还原。"
        }
        if !owned && region != .mainland { return "未确认 CH/A，不安装区码组件。请核对账户地区、Siri 语言及 ChatGPT 服务可用性。" }
        if protection == .standard {
            return "SIP 已开启，请保持原有保护。请在「屏幕时间 → 内容与隐私 → 智能与 Siri」核对智能扩展和写作工具限制。允许访问也不保证系统会提供 ChatGPT。"
        }
        if protection != .limited { return "系统保护状态异常或无法确认，Harvey 已停用系统实验。" }
        if !owned { return "仅在已备份、了解内核扩展风险并决定继续时，单独确认安装。" }
        if region != .us { return "尚未读到 LL/A。重启后重新检测，勿反复安装。" }
        if eligibility.denied { return "系统资格仍未通过。请核对语言、账户地区和启动盘。必要时单独刷新资格。" }
        return "系统报告 LL/A。若仍只有千问，请先核对服务地区和账户。定位实验会影响全机，完成后重启并重新查看 Siri。"
    }

    func report(_ check: Acceptance, support: WritingSupport = .unknown) -> String {
        ["Harvey Siri Lab \(Edition.display) (\(Edition.build)) · macOS \(versionText)", "区码 \(region.rawValue) · \(protection.rawValue)",
         "设备端模型接口 · \(readiness.rawValue) (\(readiness.reason))",
         "系统资格线索 · \(eligibility.hint)",
         "扩展地区线索 · \(providerHint)",
         "语言线索 · \(eligibility.language.rawValue) · 访问限制 · \(partner.access.summary)",
         "系统扩展记录 · \(partner.summary)",
         "提供方还原记录 · \(partner.backup == .none ? "无" : (partner.backup == .qwen ? "存在" : "异常"))",
         "写作工具支持 (AppKit) · \(support.rawValue) · 手动校对 \(check.proofread.rawValue)",
         "本机记录 · \(ownershipLabel) · 定位备份目录 \(locationStore ? "存在" : "未确认")",
         "包内校验 · 区码 \(regionAssetsOK ? "通过" : "失败") · 定位 \(locationAssetsOK ? "通过" : "失败")",
         "手动观察 · Siri 扩展 \(check.observed.rawValue) · 创作入口 \(check.composer.rawValue)",
         "ChatGPT · Siri \(check.observed == .enabled && check.siri ? "手动通过" : "未确认") · 写作工具 \(check.verifiedWriting ? "手动通过" : "未确认")",
         "系统原生验收（手动）· \(check.verdict.rawValue)"].joined(separator: "\n")
    }
}
