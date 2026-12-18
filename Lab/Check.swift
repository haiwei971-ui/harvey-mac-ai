import Foundation
import AppKit

/// A separate host-only executable. The only system mutation entry in this
/// build is a fatal error. It never launches or tests an installed extension.
@main
struct Checks {
    @MainActor static func main() throws {
        let root = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        try Components.verify(root)
        let modified = root.appendingPathComponent("Contents/Resources/enableMacosAI/install.sh")
        let original = try Data(contentsOf: modified)
        try (original + Data([10])).write(to: modified)
        do { try Components.verify(root); fatalError("Modified installer accepted") }
        catch { try original.write(to: modified) }
        try Components.verify(root)
        let bad = root.appendingPathComponent("Contents/Helpers/MacLocationHelper")
        try Data("dummy".utf8).write(to: bad)
        do { try Components.verify(root); fatalError("Unexpected helper accepted") } catch {}
        print("PASS verified pinned components and rejected two tampered copies")

        let regular = Protection("System Integrity Protection status: enabled.")
        let limited = Protection("System Integrity Protection status: unknown (Custom Configuration).\nApple Internal: disabled\nKext Signing: disabled\nFilesystem Protections: enabled")
        precondition(regular == .standard && limited == .limited)
        precondition(Protection("Kext Signing: disabled\nFilesystem Protections: disabled") == .unsafe)
        precondition(Protection("System Integrity Protection status: disabled.") == .unsafe)
        precondition(Protection("") == .unknown && Region("ch/a\0junk") == .mainland && Region(nil) == .unknown)
        var state = Snapshot()
        state.version = .init(majorVersion: 27, minorVersion: 2, patchVersion: 9)
        state.region = .mainland
        state.protection = limited
        precondition(!state.allows(.install, observed: .qwen))
        state.version = .init(majorVersion: 27, minorVersion: 3, patchVersion: 0)
        precondition(state.allows(.install, observed: .qwen))
        for observed in [Observation.unchecked, .available, .enabled, .pending] {
            precondition(!state.allows(.install, observed: observed))
        }
        for protection in [Protection.standard, .unsafe, .unknown] {
            state.protection = protection
            precondition(!state.allows(.install, observed: .qwen))
        }
        state.protection = limited
        state.conflict = true
        precondition(!state.allows(.install, observed: .qwen) && !state.allows(.remove, observed: .qwen))
        state.conflict = false
        let sample: [String: Any] = ["OS_ELIGIBILITY_DOMAIN_GREYMATTER": [
            "os_eligibility_answer_t": 2, "status": ["OS_ELIGIBILITY_INPUT_EXTERNAL_BOOT_DRIVE": 2]
        ] as [String: Any]]
        state.eligibility = Eligibility(try PropertyListSerialization.data(fromPropertyList: sample, format: .binary, options: 0))
        precondition(state.eligibility.externalBoot && !state.allows(.install, observed: .qwen))
        state.eligibility = Eligibility(Data("invalid".utf8))
        precondition(!state.eligibility.denied && !state.eligibility.externalBoot)
        state.installed = true
        state.owned = true
        precondition(!state.allows(.install, observed: .absent) && !state.allows(.locate, observed: .qwen))
        state.region = .us
        precondition(state.allows(.locate, observed: .qwen) && state.allows(.refresh, observed: .qwen))
        state.locationStore = true
        state.protection = .standard
        precondition(state.allows(.restore, observed: .enabled) && state.allows(.remove, observed: .unchecked))
        state.version = .init(majorVersion: 28, minorVersion: 0, patchVersion: 0)
        precondition(state.supported)
        print("PASS version, SIP, region, foreign installation, startup disk, restore paths")
        var evidence = Acceptance()
        state.readiness = .ready
        precondition(!evidence.confirmed)
        evidence.observed = .enabled
        evidence.siri = true
        precondition(!evidence.confirmed)
        evidence.writing = true
        precondition(evidence.confirmed)
        evidence.observed = .qwen
        precondition(!evidence.confirmed && !evidence.siri && !evidence.writing)
        precondition(!state.report(evidence).contains("手动通过"))
        let approval = RegionSpoofParser.classify(command: .install, exitCode: 0, rawOutput: "需要你先手动批准一次")
        precondition(Components.regionResult(approval, .install).contains("批准"))
        let partial = BuiltInLocationRunner.parseApplyOutput("applied|country_error:mock", preset: .applePark, localeNote: "")
        precondition(Components.locationResult(partial).contains("部分完成"))
        let cancel = RegionSpoofParser.classify(command: .install, exitCode: 1, rawOutput: "User canceled. (-128)")
        precondition(Components.regionResult(cancel, .install).contains("取消"))
        print("PASS approval, cancellation, partial rollback and independent manual acceptance")

        let model = LabModel()
        model.state = state
        model.propose(.install)
        precondition(model.proposal == nil)
        model.propose(.remove)
        let proposal = model.proposal!
        model.confirm(proposal, consented: false)
        precondition(!model.busy)
        model.proposal = nil
        model.propose(.restore)
        model.confirm(proposal, consented: true)
        precondition(!model.busy)
        model.proposal = nil
        print("PASS no action on denied, missing or stale consent")
        if CommandLine.arguments.contains("--window") {
            let app = NSApplication.shared
            app.setActivationPolicy(.regular)
            let delegate = LabDelegate()
            app.delegate = delegate
            Task { @MainActor in
                for _ in 0..<80 {
                    if delegate.model.state != nil, let window = delegate.window, window.isVisible {
                        precondition(!delegate.model.busy && delegate.model.proposal == nil)
                        precondition(delegate.model.evidence == Acceptance() && NSApp.modalWindow == nil)
                        window.orderOut(nil)
                        _ = delegate.applicationShouldHandleReopen(app, hasVisibleWindows: false)
                        precondition(window.isVisible)
                        print("PASS read-only host window opened and reopened without authorization")
                        exit(0)
                    }
                    try? await Task.sleep(for: .milliseconds(160))
                }
                fatalError("Host UI did not open")
            }
            app.run()
        }
    }
}
