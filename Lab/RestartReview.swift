// Local comparison only. A checkpoint never grants permission, provides model
// identity, or restores any previous result. Use fresh system data for actions.
import Foundation
import Darwin

struct ProviderRecord: Codable, Equatable {
    enum Flag: String, Codable {
        case blocked, clear, unknown
        init(_ entry: Partner.Entry) {
            switch entry {
            case .blocked: self = .blocked
            case .notBlocked: self = .clear
            default: self = .unknown
            }
        }
        var label: String {
            switch self {
            case .blocked: return "标记不可用"
            case .clear: return "未标记不可用"
            case .unknown: return "未知"
            }
        }
    }
    enum Selection: String, Codable {
        case chatGPT = "ChatGPT", qwen = "千问", unknown = "未知"
    }
    let chatGPT: Flag
    let qwen: Flag
    let selection: Selection

    init(_ state: Snapshot) {
        chatGPT = Flag(state.partner.chatGPT)
        qwen = Flag(state.partner.qwen)
        switch state.partner.selection {
        case .chatGPT: selection = .chatGPT
        case .qwen: selection = .qwen
        case nil: selection = .unknown
        }
    }

    var summary: String {
        "ChatGPT \(chatGPT.label) · 千问 \(qwen.label) · 偏好 \(selection.rawValue)"
    }
}

struct RestartReview: Equatable {
    enum Boot: String { case same = "本次启动内", changed = "已检测到重启", unknown = "重启未确认", none = "无对照记录" }
    private struct Checkpoint: Codable, Equatable {
        let schema: Int
        let boot: UUID?
        let provider: ProviderRecord
    }
    private static let key = "HarveyNativeReviewV1"
    private let checkpoint: Checkpoint?
    let invalid: Bool
    var previous: ProviderRecord? { checkpoint?.provider }
    var hasRecord: Bool { invalid || previous != nil }

    init(defaults: UserDefaults) {
        let raw = defaults.object(forKey: Self.key)
        if let data = raw as? Data, data.count <= 1024,
           let item = try? JSONDecoder().decode(Checkpoint.self, from: data), item.schema == 1 {
            checkpoint = item
            invalid = false
        } else {
            checkpoint = nil
            invalid = raw != nil
        }
    }

    // This random ID describes a single boot, not the device. Never export it.
    static func currentBoot() -> UUID? {
        var bytes = [CChar](repeating: 0, count: 64)
        var size = bytes.count
        let result = bytes.withUnsafeMutableBytes { buffer in
            sysctlbyname("kern.bootsessionuuid", buffer.baseAddress, &size, nil, 0)
        }
        guard result == 0, size > 0, size <= bytes.count,
              let end = bytes.firstIndex(of: 0), end == 36 else { return nil }
        return UUID(uuidString: String(cString: bytes))
    }

    func boot(_ current: UUID?) -> Boot {
        guard let checkpoint else { return invalid ? .unknown : .none }
        guard let prior = checkpoint.boot, let current else { return .unknown }
        return prior == current ? .same : .changed
    }

    // No automatic overwrite on launch, completion, foreground, or reboot.
    static func save(_ snapshot: Snapshot, boot: UUID?, defaults: UserDefaults) -> Bool {
        let entry = Checkpoint(schema: 1, boot: boot, provider: ProviderRecord(snapshot))
        guard snapshot.supported, let data = try? JSONEncoder().encode(entry) else { return false }
        defaults.set(data, forKey: key)
        return RestartReview(defaults: defaults).checkpoint == entry
    }

    static func forget(defaults: UserDefaults) -> Bool {
        defaults.removeObject(forKey: key)
        return defaults.object(forKey: key) == nil
    }

    func summary(_ current: Snapshot, boot currentBoot: UUID?) -> String {
        if invalid { return "对照记录不可读，当前结果按本次读取显示。" }
        let flag = ProviderRecord(current).chatGPT
        let prefix = previous == nil ? "" : boot(currentBoot).rawValue + " · "
        switch flag {
        case .unknown: return prefix + "ChatGPT 状态未知"
        case .blocked: return prefix + "ChatGPT 标记不可用"
        case .clear:
            if previous?.chatGPT == .blocked { return prefix + "ChatGPT 不可用标记已解除" }
            return prefix + "ChatGPT 未标记不可用"
        }
    }

    // Whitelist the only fields that can reach the pasteboard. No boot token,
    // account, file contents, prompt, raw plist, or previous authorization.
    func report(_ current: Snapshot, boot: UUID?, evidence: Acceptance) -> String {
        var lines = ["Harvey Session · Build \(Edition.build) · macOS \(current.versionText)",
                     summary(current, boot: boot)]
        if let previous { lines.append("保存时 · " + previous.summary) }
        lines.append("本次 · " + ProviderRecord(current).summary)
        lines.append("手动观察 · Siri \(evidence.observed.rawValue) · Compose \(evidence.composer.rawValue)")
        let conflict = current.resultConflict(evidence)
        lines.append("手动结果 · Siri " + (!conflict && evidence.observed == .enabled && evidence.siri ? "已确认" : "未确认")
                     + " · Compose " + (!conflict && evidence.verifiedWriting ? "已确认" : "未确认"))
        lines.append(current.nativeStatus(evidence))
        return lines.joined(separator: "\n")
    }
}

// Never mix partial readings across samples. An intervening change invalidates
// both acceptance and outstanding consent, even when the first value returns.
struct NativeSamples {
    static let limit = 5
    private(set) var last: Snapshot?
    private(set) var stable = false
    private(set) var changed = false
    private(set) var count = 0
    var complete: Bool { stable || count >= Self.limit }

    mutating func accept(_ current: Snapshot, baseline: Snapshot?) {
        guard !complete else { return }
        if let old = last ?? baseline, old != current { changed = true }
        stable = last == current
        last = current
        count += 1
    }
}

extension Snapshot {
    func resultConflict(_ check: Acceptance) -> Bool {
        check.observed == .enabled && (partner.chatGPT == .blocked || partner.access.denied)
    }

    func nativeStatus(_ check: Acceptance) -> String {
        if resultConflict(check) { return "扩展记录与界面冲突，请重新核对" }
        if check.observed == .enabled && check.composer == .writeWithSiri {
            return "未通过 · Write with Siri 未确认 Compose 由 ChatGPT 提供"
        }
        return check.verdict.rawValue
    }

    func canReviewClassic(_ check: Acceptance) -> Bool {
        canReviewSettings && check.observed == .enabled && check.composer == .writeWithSiri &&
            !resultConflict(check) && partner.chatGPT == .notBlocked
    }
}
