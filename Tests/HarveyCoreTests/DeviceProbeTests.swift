import Foundation
import XCTest
@testable import HarveyCore

final class DeviceProbeTests: XCTestCase {
    func testDeploymentFloorUsesActualSystemVersion() throws {
        for (major, minor, allowed) in [(26, 9, false), (27, 0, false), (27, 2, false),
                                        (27, 3, true), (27, 4, true), (28, 0, true)] {
            let os = OperatingSystemVersion(majorVersion: major, minorVersion: minor, patchVersion: 9)
            if allowed {
                XCTAssertNoThrow(try DeviceProbe.eligible(os, confirmed: true))
                XCTAssertThrowsError(try DeviceProbe.eligible(os, confirmed: false)) {
                    XCTAssertEqual($0 as? DeviceProbe.Failure, .unconfirmedDevice)
                }
            } else {
                XCTAssertThrowsError(try DeviceProbe.eligible(os, confirmed: true)) {
                    XCTAssertEqual($0 as? DeviceProbe.Failure, .unsupportedSystem)
                }
            }
        }
    }

    func testWrongModelOrDigestCannotPassAsGemma() throws {
        let digest = DeviceProbe.digest
        XCTAssertEqual(digest.count, 64)
        func sample(_ name: String, _ family: String, _ hash: String) throws -> Data {
            try JSONSerialization.data(withJSONObject: ["models": [
                ["name": name, "digest": hash, "details": ["family": family]] as [String: Any]
            ]])
        }
        try DeviceProbe.verifyModels(sample("gemma3:1b", "gemma3", digest))
        for invalid in [try sample("qwen2.5:0.5b", "qwen2", digest),
                        try sample("gemma3:1b", "qwen2", digest),
                        try sample("gemma3:1b", "gemma3", String(digest.prefix(12))),
                        try sample("gemma3:1b", "gemma3", String(repeating: "0", count: 64)),
                        Data("{}".utf8), Data()] {
            XCTAssertThrowsError(try DeviceProbe.verifyModels(invalid))
        }
    }

    func testChineseCharactersAloneAreInsufficient() throws {
        XCTAssertThrowsError(try DeviceProbe.checkReply("你好"))
        XCTAssertThrowsError(try DeviceProbe.checkReply("fruit"))
        try DeviceProbe.checkReply("都属于水果。")
    }
}
