#!/bin/bash
# Run library tests independently of the app. This temporary harness contains no
# app target, AppKit shell, system service, real credentials or user preferences.
set -euo pipefail
cd "$(dirname "$0")/.."
work="$(mktemp -d "$RUNNER_TEMP/harvey-core.XXXXXX")"
mkdir -p "$work/Sources" "$work/Tests"
cp -R Sources/HarveyCore "$work/Sources/"
cp -R Tests/HarveyCoreTests "$work/Tests/"
cat > "$work/Package.swift" <<'SWIFT'
// swift-tools-version: 5.9
import PackageDescription
import Foundation

let host = ProcessInfo.processInfo.operatingSystemVersion
let package = Package(
    name: "CoreChecks",
    platforms: [.macOS("\(host.majorVersion).0")],
    targets: [
        .target(name: "HarveyCore"),
        .testTarget(name: "HarveyCoreTests", dependencies: ["HarveyCore"])
    ]
)
SWIFT
swift test --package-path "$work" 2>&1 | tee "$work/tests.log"
grep -Eq 'Executed [1-9][0-9]* tests?, with 0 failures' "$work/tests.log"
grep -Eq "Test Case .*TextToolsTests.*testSwitchingRouteDropsHistoryAndDoesNotRestoreItOnReturn.*passed" "$work/tests.log"
grep -Eq "Test Case .*RemoteAPITests.*testDeepSeekOfficialWireContract.*passed" "$work/tests.log"
grep -Eq "Test Case .*APITransportTests.*testSimulatedDeepSeekCheck.*passed" "$work/tests.log"
echo "PASS standalone core XCTest suite. No app was launched."
