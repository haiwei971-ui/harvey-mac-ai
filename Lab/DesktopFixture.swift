// Compiled exclusively into a disposable UI-test target. Its link step does
// not include Operations.swift, the vendor engine, helpers or payloads.
import Foundation
private final class DesktopPartner: PartnerStore {
    static let shared = DesktopPartner()
    private let lock = NSLock()
    private var state = Partner(selection: .qwen, enabled: false, chatGPT: .notBlocked, qwen: .notBlocked)
    func read() -> Partner { lock.withLock { state } }
    func saveBackup(_ keep: Bool) -> Bool {
        lock.withLock { state.backup = keep ? .qwen : .none }
        return true
    }
    func select(_ provider: Partner.Provider) -> Bool {
        lock.withLock { state.selection = provider }
        return true
    }
}

enum Hardware {
    static var fixtureBoot: UUID? {
        let changed = CommandLine.arguments.contains("--later-boot")
        return UUID(uuidString: changed ? "00000000-0000-4000-8000-000000000002" :
                                         "00000000-0000-4000-8000-000000000001")
    }

    static var choiceStore: PartnerStore { DesktopPartner.shared }
    @MainActor static func writingSupport() -> WritingSupport { .supported }
    static func updatingProvider(_ baseline: Snapshot) -> Snapshot { read() }

    static func read() -> Snapshot {
        var snapshot = Snapshot()
        snapshot.version = .init(majorVersion: 27, minorVersion: 3, patchVersion: 0)
        snapshot.region = .mainland
        snapshot.readiness = .ready
        snapshot.protection = .limited
        snapshot.regionAssetsOK = true
        snapshot.locationAssetsOK = true
        if CommandLine.arguments.contains("--mainland-read-only") {
            snapshot.readiness = .ineligible
            snapshot.protection = .standard
            snapshot.eligibility.readable = true
            snapshot.eligibility.policy = .mainland
            snapshot.eligibility.language = .matched
            snapshot.eligibility.policyInputs = [.device]
            snapshot.sessionRegion = .mainland
            snapshot.partner = Partner(selection: .chatGPT, enabled: true, chatGPT: .blocked, qwen: .notBlocked)
        }
        if CommandLine.arguments.contains("--later-boot") {
            snapshot.protection = .standard
            snapshot.eligibility.readable = true
            snapshot.eligibility.policy = .other
            snapshot.sessionRegion = .other
            snapshot.partner = Partner(selection: .chatGPT, enabled: true, chatGPT: .notBlocked, qwen: .notBlocked)
        }
        if CommandLine.arguments.contains("--partner-fixture") {
            snapshot.protection = .standard
            snapshot.readiness = .ineligible
            snapshot.partner = DesktopPartner.shared.read()
        }
        if CommandLine.arguments.contains("--choice-fixture") {
            snapshot.protection = .standard
            snapshot.eligibility.readable = true
            snapshot.eligibility.policy = .other
            snapshot.eligibility.language = .matched
            snapshot.sessionRegion = .other
            snapshot.partner = DesktopPartner.shared.read()
        }
        if CommandLine.arguments.contains("--cache-mismatch") {
            snapshot.region = .us
            snapshot.protection = .standard
            snapshot.eligibility.readable = true
            snapshot.eligibility.policy = .other
            snapshot.sessionRegion = .mainland
        }
        return snapshot
    }
}

enum Components {
    static func run(_ change: Change, checked: Snapshot, observed: Observation, composer: ComposeProvider) -> Notice {
        precondition(Bundle.main.bundleIdentifier == "org.example.dragfixture")
        if change.partnerChange {
            return PartnerTransaction.run(change, expected: checked.partner, store: DesktopPartner.shared)
        }
        if change == .reloadSession { return Notice(.info, "模拟刷新") }
        Thread.sleep(forTimeInterval: 5)
        return Notice(.cancelled, "模拟授权已取消")
    }
}
