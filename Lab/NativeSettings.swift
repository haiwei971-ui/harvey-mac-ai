import AppKit

// Fixed destinations only. Navigation does not enable an extension, sign in,
// accept terms, transmit a prompt, or establish what the Settings window shows.
enum NativeSettings: String, CaseIterable {
    case setup = "com.apple.Siri-Settings.extension?ExternalAIModel&view=setUpChatGPT"
    case siri = "com.apple.Siri-Settings.extension"
    case privacy = "com.apple.settings.PrivacySecurity.extension"
    case language = "com.apple.Localization-Settings.extension"
    case restrictions = "com.apple.Screen-Time-Settings.extension?path=content-and-privacy"
    case account = "com.apple.systempreferences.AppleIDSettings"

    var url: URL { URL(string: "x-apple.systempreferences:" + rawValue)! }
    var path: String {
        switch self {
        case .siri: return "Apple 智能与 Siri"
        case .setup: return "Apple 智能与 Siri → 扩展"
        case .privacy: return "隐私与安全性"
        case .language: return "通用 → 语言与地区"
        case .restrictions: return "屏幕时间 → 内容与隐私 → 智能与 Siri"
        case .account: return "Apple 账户 → 媒体与购买项目"
        }
    }

    @MainActor func open(observed: Observation = .unchecked) async -> Bool {
        if self == .setup {
            guard observed == .available else { return false }
            let fresh = await Task.detached { Hardware.updatingProvider(Snapshot()) }.value
            guard !Task.isCancelled, fresh.canOpenSetup(observed) else { return false }
        }
        return await openPane()
    }

    // Keep the unguarded navigation primitive private in all app targets.
    @MainActor private func openPane() async -> Bool {
        let settings = URL(fileURLWithPath: "/System/Applications/System Settings.app", isDirectory: true)
        guard Bundle(url: settings)?.bundleIdentifier == "com.apple.systempreferences" else { return false }
        do {
            let target = try await NSWorkspace.shared.open([url], withApplicationAt: settings, configuration: .init())
            return target.bundleIdentifier == "com.apple.systempreferences"
        } catch { return false }
    }

    @MainActor static func openNotes() -> Bool {
        let notes = URL(fileURLWithPath: "/System/Applications/Notes.app", isDirectory: true)
        return Bundle(url: notes)?.bundleIdentifier == "com.apple.Notes" && NSWorkspace.shared.open(notes)
    }
}
