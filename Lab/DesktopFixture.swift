// Compiled exclusively into a disposable UI-test target. Its link step does
// not include Operations.swift, the vendor engine, helpers or payloads.
import Foundation
enum Hardware {
    @MainActor static func writingSupport() -> WritingSupport { .supported }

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
            snapshot.sessionRegion = .mainland
        }
        if CommandLine.arguments.contains("--cache-mismatch") {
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
        if change == .reloadSession { return Notice(.info, "模拟刷新") }
        Thread.sleep(forTimeInterval: 5)
        return Notice(.cancelled, "模拟授权已取消")
    }
}
