import Foundation
import FoundationModels
import IOKit

enum Hardware {
    static func read() -> Snapshot {
        var s = Snapshot()
        s.region = Region(readRegion())
        s.protection = Protection(protectionText())
        switch SystemLanguageModel.default.availability {
        case .available: s.readiness = .ready
        case .unavailable(.appleIntelligenceNotEnabled): s.readiness = .off
        case .unavailable(.deviceNotEligible): s.readiness = .ineligible
        case .unavailable(.modelNotReady): s.readiness = .pending
        default: s.readiness = .unknown
        }
        for folder in ["eligibilityd", "os_eligibility"] {
            let path = "/private/var/db/\(folder)/eligibility.plist"
            if let file = FileHandle(forReadingAtPath: path) {
                defer { try? file.close() }
                s.eligibility = Eligibility(try? file.read(upToCount: 2_097_153))
                break
            }
        }
        let exists = FileManager.default.fileExists(atPath:)
        s.owned = exists("/private/var/db/io.github.haiwei971.harvey-siri-lab.region-v1")
        s.locationStore = exists("/private/var/db/io.github.haiwei971.harvey-siri-lab.location-v1")
        s.installed = exists("/Library/Extensions/RegionSpoof.kext")
        s.conflict = !s.owned && (s.installed || exists("/Library/LaunchDaemons/com.local.regionkext.plist")
            || exists("/Library/Application Support/MacOverseas") || exists("/usr/local/bin/region-kext-load.sh"))
        return s
    }

    private static func readRegion() -> String? {
        let device = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPlatformExpertDevice"))
        guard device != 0 else { return nil }
        defer { IOObjectRelease(device) }
        let value = IORegistryEntryCreateCFProperty(device, "region-info" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue()
        if let data = value as? Data { return String(data: data.prefix(64), encoding: .utf8) }
        return value as? String
    }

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
}
