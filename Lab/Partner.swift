import Foundation

// macOS implementation details, not an API for listing or enabling extensions.
// Only an exact, known selection is reversible. Don't retain other preference data.
struct Partner: Equatable {
    enum Provider: String {
        case qwen = "com.apple.external.snowflake"
        case chatGPT = "com.apple.openai.chatgpt"
        var title: String { self == .chatGPT ? "ChatGPT" : "千问" }
    }
    enum Backup { case none, qwen, invalid }

    struct Access: Equatable {
        enum Setting: String {
            case missing = "未读到", allowed = "值为允许", denied = "值为禁止", invalid = "无法识别"
            init(_ raw: Any?) {
                guard raw != nil else { self = .missing; return }
                guard let allowed = Partner.flag(raw) else { self = .invalid; return }
                self = allowed ? .allowed : .denied
            }
        }
        var integrations = Setting.missing
        var writing = Setting.missing
        var managed = false
        var denied: Bool { integrations == .denied || writing == .denied }
        var stop: Bool { denied || managed || integrations == .invalid || writing == .invalid }
        var summary: String {
            "智能扩展 " + integrations.rawValue + " · 写作工具 " + writing.rawValue + (managed ? " · 受管理" : "")
        }
    }

    // A missing key is not a negative answer. Do not keep the raw value or
    // unknown provider IDs. Only the last two states carry a usable flag.
    enum Entry: String {
        case noList = "未读到列表"
        case badList = "列表格式异常"
        case noEntry = "没有记录"
        case badEntry = "记录格式异常"
        case noFlag = "缺少标志"
        case badFlag = "标志格式异常"
        case blocked = "标记不可用"
        case notBlocked = "未标记不可用"

        var unavailable: Bool? {
            switch self {
            case .blocked: return true
            case .notBlocked: return false
            default: return nil
            }
        }
    }

    var selection: Provider?
    // siri.generativeassistantsettings.isEnabled carries no provider identity.
    // Treat true or unknown as a veto on preference changes, never as proof of activation.
    var enabled: Bool?
    var chatGPT = Entry.noList
    var qwen = Entry.noList
    var chatGPTUnavailable: Bool? { chatGPT.unavailable }
    var qwenUnavailable: Bool? { qwen.unavailable }
    var restricted = false
    var backup = Backup.none
    var access = Access()

    // Do not coerce arbitrary numbers or strings to a permission or an off switch.
    static func flag(_ value: Any?) -> Bool? {
        guard let n = value as? NSNumber,
              ["c", "s", "i", "l", "q", "B"].contains(String(cString: n.objCType)) else { return nil }
        if n == 0 { return false }
        if n == 1 { return true }
        return nil
    }

    static func parse(selection: Any?, settings: Any?, enabled: Any?, restricted: Bool, backup: Backup,
                      access: Access = Access()) -> Partner {
        let entries = settings as? [String: Any]
        func entry(_ provider: Provider) -> Entry {
            guard settings != nil else { return .noList }
            guard let entries else { return .badList }
            guard let raw = entries[provider.rawValue] else { return .noEntry }
            guard let item = raw as? [String: Any] else { return .badEntry }
            guard let value = item["unavailable"] else { return .noFlag }
            guard let blocked = flag(value) else { return .badFlag }
            return blocked ? .blocked : .notBlocked
        }
        return Partner(selection: (selection as? String).flatMap(Provider.init(rawValue:)),
                       enabled: flag(enabled), chatGPT: entry(.chatGPT),
                       qwen: entry(.qwen), restricted: restricted || access.stop, backup: backup, access: access)
    }

    var canChoose: Bool {
        !restricted && backup == .none && enabled == false && selection == .qwen &&
        chatGPTUnavailable == false && qwenUnavailable != nil
    }

    var canRestore: Bool {
        backup == .qwen && !restricted && enabled == false && selection == .chatGPT
    }

    var selectionConflict: String? {
        guard selection == .chatGPT, chatGPT == .blocked else { return nil }
        return "偏好已是 ChatGPT，但系统记录将它标为不可用。Siri 助手标志不能证明 ChatGPT 已启用。无需重复切换偏好。"
    }

    var summary: String {
        let which = selection?.title ?? "未知"
        let status = enabled.map { $0 ? "开" : "关" } ?? "未知"
        return "偏好 " + which + " · Siri 助手标志 " + status + " · ChatGPT " + chatGPT.rawValue +
            " · 千问 " + qwen.rawValue + (restricted ? " · 受限" : "") +
            (selectionConflict == nil ? "" : " · 所选提供方被标为不可用")
    }

    var recoveryHelp: String {
        if backup == .invalid { return "还原记录格式异常，已停止更改。不会覆盖现有选择。" }
        if selection == .qwen { return "当前偏好已是千问。可仅清除 Harvey 的本次还原记录。" }
        if restricted { return "偏好受到管理或限制。无法写入，请保留还原记录。" }
        if selection != .chatGPT { return "提供方已变更或不可读。不会覆盖当前选择。" }
        if enabled != false { return "未能确认 Siri 助手标志为关，暂停还原并保留记录。请核对系统设置后重新检测。" }
        return "可恢复为之前的千问偏好。还原不启用千问。"
    }
}

// The write interface can express just the two provider IDs and our own receipt.
// No method can edit availability, enablement, consent, region or account data.
protocol PartnerStore {
    func read() -> Partner
    func saveBackup(_ keep: Bool) -> Bool
    func select(_ provider: Partner.Provider) -> Bool
}

enum PartnerTransaction {
    static func run(_ action: Change, expected: Partner, store: PartnerStore,
                    stillValid: (Partner) -> Bool = { _ in true }) -> Notice {
        let changed = Notice(.warning, "提供方设置已变化，本次操作停止。请重新检测。")
        let uncertain = Notice(.failure, "无法确认提供方偏好已保存。请重新检测，并保留还原记录。")
        let cleanup = Notice(.warning, "还原记录尚未清除。请重新检测，不要重复切换。")
        guard store.read() == expected, stillValid(expected) else { return changed }
        switch action {
        case .chooseChatGPT:
            guard expected.canChoose else { return changed }
            var staged = expected
            staged.backup = .qwen
            guard store.saveBackup(true), store.read() == staged else {
                return Notice(.failure, "未能核实原偏好备份，未写入系统选择。请重新检测。")
            }
            guard stillValid(staged) else {
                return Notice(.warning, "备份后系统状态变化或确认过期，未切换。已保留还原记录。")
            }
            guard store.select(.chatGPT) else { return uncertain }
            staged.selection = .chatGPT
            guard store.read() == staged else { return uncertain }
            return Notice(.info, "已读回 ChatGPT 偏好，启用状态未确认。请重新打开 Siri 设置，查看是否出现 ChatGPT，并由你决定是否开启。")
        case .restorePartner:
            guard expected.canRestore, store.select(.qwen) else { return uncertain }
            var restored = expected
            restored.selection = .qwen
            guard store.read() == restored else { return uncertain }
            guard stillValid(restored) else { return cleanup }
            restored.backup = .none
            guard store.saveBackup(false), store.read() == restored else { return cleanup }
            return Notice(.info, "已读回原来的千问偏好，未开启扩展。")
        case .clearPartnerBackup:
            guard expected.backup == .qwen, expected.selection == .qwen else { return changed }
            var cleared = expected
            cleared.backup = .none
            guard store.saveBackup(false), store.read() == cleared else { return cleanup }
            return Notice(.info, "已清除 Harvey 的偏好还原记录，未修改系统设置。")
        default: return changed
        }
    }
}
