import Foundation
import FoundationModels
import AppKit
import IOKit
import Darwin

enum Hardware {
    @MainActor static func writingSupport() -> WritingSupport {
        NSWritingToolsCoordinator.isWritingToolsAvailable ? .supported : .unsupported
    }

    static func updatingProvider(_ baseline: Snapshot) -> Snapshot {
        var s = baseline
        s.region = Region(readRegion())
        s.partner = PartnerPreferences().read()
        s.eligibility = Eligibility()
        // Only this single current-user preference. No account or location database.
        let cached = CFPreferencesCopyValue("com.apple.gms.availability.pendingOrOptedInRegion" as CFString,
                                            "com.apple.gms.availability" as CFString,
                                            kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
        s.sessionRegion = SessionRegion(cached as? String)
        switch SystemLanguageModel.default.availability {
        case .available: s.readiness = .ready
        case .unavailable(.appleIntelligenceNotEnabled): s.readiness = .off
        case .unavailable(.deviceNotEligible): s.readiness = .ineligible
        case .unavailable(.modelNotReady): s.readiness = .pending
        default: s.readiness = .unknown
        }
        // Prefer a complete record, without combining data from two different files.
        var fallback: Eligibility?
        for folder in ["eligibilityd", "os_eligibility"] {
            let path = "/private/var/db/\(folder)/eligibility.plist"
            if let file = FileHandle(forReadingAtPath: path) {
                defer { try? file.close() }
                let candidate = Eligibility(try? file.read(upToCount: 2_097_153))
                if candidate.readable { s.eligibility = candidate; break }
                if fallback == nil && candidate != Eligibility() { fallback = candidate }
            }
        }
        if !s.eligibility.readable, let fallback { s.eligibility = fallback }
        return s
    }

    #if !SESSION_TRIAL
    static func read() -> Snapshot {
        var s = updatingProvider(Snapshot())
        s.protection = Protection(protectionText())
        inventory(&s)
        let bundle = Bundle.main.bundleURL
        s.regionAssetsOK = (try? Components.verify(bundle, scope: .region)) != nil
        s.locationAssetsOK = (try? Components.verify(bundle, scope: .location)) != nil
        return s
    }

    enum Node { case missing, directory, file, invalid }

    static func classify(_ info: stat, expectedMode: mode_t? = nil) -> Node {
        let mode = info.st_mode
        guard info.st_uid == 0, mode & 0o022 == 0 else { return .invalid }
        if let expectedMode, mode & 0o7777 != expectedMode { return .invalid }
        if mode & S_IFMT == S_IFDIR { return .directory }
        return mode & S_IFMT == S_IFREG && info.st_nlink == 1 ? .file : .invalid
    }

    static func inventory(_ state: inout Snapshot) {
        func node(_ path: String, mode: mode_t? = nil) -> Node {
            var info = stat()
            if lstat(path, &info) == 0 { return classify(info, expectedMode: mode) }
            return errno == ENOENT ? .missing : .invalid
        }
        let receipt = node("/private/var/db/io.github.haiwei971.harvey-siri-lab.region-v1", mode: 0o755)
        let storage = node("/private/var/db/io.github.haiwei971.harvey-siri-lab.location-v1", mode: 0o700)
        let kext = node("/Library/Extensions/RegionSpoof.kext")
        let service = node("/Library/LaunchDaemons/com.local.regionkext.plist")
        let folder = node("/Library/Application Support/MacOverseas")
        let loader = folder == .directory ? node("/Library/Application Support/MacOverseas/region-kext-load.sh") : .missing
        let legacy = node("/usr/local/bin/region-kext-load.sh")
        state.owned = receipt == .directory
        state.installed = kext == .directory
        state.locationStore = storage == .directory
        state.startupFiles = service == .file && loader == .file
        state.inventoryUnknown = [receipt, storage, kext, folder].contains { $0 == .invalid || $0 == .file }
            || [loader, service].contains { $0 == .invalid || $0 == .directory }
        state.conflict = legacy != .missing || (!state.owned && [kext, service, folder].contains { $0 != .missing })
    }

    #endif

    private static func readRegion() -> String? {
        let device = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPlatformExpertDevice"))
        guard device != 0 else { return nil }
        defer { IOObjectRelease(device) }
        let value = IORegistryEntryCreateCFProperty(device, "region-info" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue()
        if let data = value as? Data { return String(data: data.prefix(64), encoding: .utf8) }
        return value as? String
    }

    #if !SESSION_TRIAL
    private static func protectionText() -> String {
        let process = Process(), pipe = Pipe()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/csrutil")
        process.arguments = ["status"]
        process.environment = ["LC_ALL": "C", "PATH": "/usr/bin:/bin:/usr/sbin:/sbin"]
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch { return "" }
        DispatchQueue.global().asyncAfter(deadline: .now() + 4) {
            if process.isRunning { process.terminate() }
        }
        let output = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return process.terminationStatus == 0 ? String(decoding: output, as: UTF8.self) : ""
    }
    #endif
}
