// Compiled exclusively into a disposable UI-test target. Its link step does
// not include Operations.swift, the vendor engine, helpers or payloads.
import Foundation
enum Hardware {
    static func read() -> Snapshot {
        var snapshot = Snapshot()
        snapshot.version = .init(majorVersion: 27, minorVersion: 3, patchVersion: 0)
        snapshot.region = .mainland
        snapshot.readiness = .ready
        snapshot.protection = .limited
        snapshot.regionAssetsOK = true
        snapshot.locationAssetsOK = true
        return snapshot
    }
}

enum Components {
    static func run(_ change: Change, checked: Snapshot, observed: Observation) -> Notice {
        precondition(Bundle.main.bundleIdentifier == "org.example.dragfixture")
        Thread.sleep(forTimeInterval: 5)
        return Notice(.cancelled, "模拟授权已取消")
    }
}
