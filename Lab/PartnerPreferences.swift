import Foundation
import Darwin

// No root helper or direct plist edits. Only the current user's any-host domain.
struct PartnerPreferences {
    private let partners = "com.apple.generativepartnerservicesettings" as CFString
    private let assistant = "com.apple.siri.generativeassistantsettings" as CFString
    private let app = "io.github.haiwei971-ui.harvey-siri-lab" as CFString
    private let selection = "selectedLLMId" as CFString
    private let entries = "AllLLMUISettings" as CFString
    private let enabled = "isEnabled" as CFString
    private let receipt = "HarveyOriginalProviderV1" as CFString

    private func value(_ key: CFString, _ domain: CFString) -> Any? {
        CFPreferencesCopyValue(key, domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
    }

    private var restricted: Bool {
        if getuid() == 0 || getuid() != geteuid() ||
            CFPreferencesAppValueIsForced(selection, partners) ||
            CFPreferencesAppValueIsForced(entries, partners) ||
            CFPreferencesAppValueIsForced(enabled, assistant) ||
            CFPreferencesAppValueIsForced(receipt, app) { return true }
        let restrictions = "com.apple.applicationaccess" as CFString
        for name in ["allowExternalIntelligenceIntegrations", "allowWritingTools"] {
            let key = name as CFString
            if CFPreferencesAppValueIsForced(key, restrictions) { return true }
            if let setting = CFPreferencesCopyAppValue(key, restrictions), Partner.flag(setting) != true { return true }
        }
        return false
    }

    func read() -> Partner {
        var backup = Partner.Backup.none
        if let original = value(receipt, app) {
            backup = (original as? String) == Partner.Provider.qwen.rawValue ? .qwen : .invalid
        }
        return Partner.parse(selection: value(selection, partners), settings: value(entries, partners),
                             enabled: value(enabled, assistant), restricted: restricted, backup: backup)
    }
}

#if !LAB_TEST
extension PartnerPreferences: PartnerStore {
    func saveBackup(_ keep: Bool) -> Bool {
        guard getuid() != 0, getuid() == geteuid(), !CFPreferencesAppValueIsForced(receipt, app) else { return false }
        let before = read()
        guard keep ? before.canChoose : (before.backup == .qwen && before.selection == .qwen) else { return false }
        let original: CFString? = keep ? Partner.Provider.qwen.rawValue as CFString : nil
        CFPreferencesSetValue(receipt, original, app, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
        return CFPreferencesSynchronize(app, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
    }

    func select(_ provider: Partner.Provider) -> Bool {
        // Recheck the switch and managed state immediately before touching the only system key.
        var current = read()
        guard current.backup == .qwen else { return false }
        if provider == .chatGPT {
            current.backup = .none
            guard current.canChoose else { return false }
        } else {
            guard current.canRestore else { return false }
        }
        CFPreferencesSetValue(selection, provider.rawValue as CFString, partners, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
        return CFPreferencesSynchronize(partners, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
    }
}
#endif
