import Foundation
import XCTest
@testable import HarveyCore

final class RemoteAPITests: XCTestCase {
    private let supported = OperatingSystemVersion(majorVersion: 27, minorVersion: 3, patchVersion: 0)
    private let custom = "https://gateway.invalid/private/v1"

    private func object(_ request: URLRequest) throws -> [String: Any] {
        let data = try XCTUnwrap(request.httpBody)
        return try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    func testDeepSeekOfficialWireContract() throws {
        XCTAssertEqual(DeepSeek.allCases.map(\.rawValue), ["deepseek-flash", "deepseek-v4-pro"])
        for choice in DeepSeek.allCases {
            let model = try choice.model()
            let request = try model.request(prompt: "你好", key: "dummy-fixture")
            XCTAssertEqual(request.httpMethod, "POST")
            XCTAssertEqual(request.url?.absoluteString, "https://api.deepseek.com/chat/completions")
            XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer dummy-fixture")
            let body = try object(request)
            XCTAssertEqual(body["model"] as? String, choice.rawValue)
            XCTAssertEqual(body["thinking"] as? [String: String], ["type": "disabled"])
            XCTAssertEqual(body["stream"] as? Bool, false)
            XCTAssertEqual(body["messages"] as? [[String: String]], [["role": "user", "content": "你好"]])
            XCTAssertFalse(String(decoding: request.httpBody!, as: UTF8.self).contains("dummy-fixture"))
        }
    }

    func testCustomAPIWithSameModelStaysIndependent() throws {
        let official = try DeepSeek.flash.model()
        var history = Conversation()
        history.reset(enabled: true)
        let first = try history.begin("private", for: official)
        XCTAssertTrue(history.finish(first, answer: "private reply"))
        for address in [custom, "https://api.deepseek.com.invalid", "https://api.deepseek.com/other"] {
            let other = try Model(backend: .remote, name: official.name, remoteBase: address)
            let next = try history.begin("new", for: other)
            let request = try next.request(key: "dummy")
            let payload = try object(request)
            XCTAssertNil(other.deepSeek)
            XCTAssertNil(payload["thinking"])
            XCTAssertEqual(request.url?.absoluteString, address + "/chat/completions")
            XCTAssertEqual(payload["messages"] as? [[String: String]], [["role": "user", "content": "new"]])
            XCTAssertFalse(history.enabled)
        }
    }

    func testMainlandAPICheckRequiresConsentSystemAndKey() throws {
        let model = try DeepSeek.flash.model()
        let old = OperatingSystemVersion(majorVersion: 27, minorVersion: 2, patchVersion: 99)
        XCTAssertThrowsError(try RemoteCheck.request(model: model, key: "unit", system: old, confirmed: true))
        XCTAssertThrowsError(try RemoteCheck.request(model: model, key: "unit", system: supported, confirmed: false))
        XCTAssertThrowsError(try RemoteCheck.request(model: model, key: "", system: supported, confirmed: true))
        let local = try Model(backend: .ollama, name: "fixture")
        XCTAssertThrowsError(try RemoteCheck.request(model: local, key: "unit", system: supported, confirmed: true))
        let request = try RemoteCheck.request(model: model, key: "unit", system: supported, confirmed: true)
        let payload = try object(request)
        XCTAssertEqual(payload["messages"] as? [[String: String]], [["role": "user", "content": LocalCheck.prompt]])
    }

    func testOnlyFixedReportFieldsAndExpectedTerm() throws {
        let model = try Model(backend: .remote, name: "sensitive", remoteBase: custom)
        XCTAssertThrowsError(try RemoteCheck.report(model: model, system: supported, reply: "中文"))
        let report = try RemoteCheck.report(model: model, system: supported, reply: "水果 secret-response")
        for value in ["secret", "sensitive", "gateway", "水果", "private"] {
            XCTAssertFalse(report.contains(value))
        }
        XCTAssertTrue(report.contains("27.3.0"))
        XCTAssertTrue(report.contains("route=custom-https"))
        let official = try RemoteCheck.report(model: DeepSeek.pro.model(), system: supported, reply: "水果")
        XCTAssertTrue(official.contains("route=api.deepseek.com requested=deepseek-v4-pro"))
        XCTAssertTrue(official.contains("siri=untested"))
    }

    func testSelectionsRequireExplicitRemotePathAndKey() throws {
        let text = "  Hello, 朋友\n"
        let model = try DeepSeek.flash.model()
        let local = try Model(backend: .studio, name: "test")
        for operation in TextOperation.allCases {
            let selection = try Selection(text: text, operation: operation, language: .chinese)
            XCTAssertThrowsError(try selection.request(for: model))
            XCTAssertThrowsError(try selection.remoteRequest(for: local, key: "dummy"))
            XCTAssertThrowsError(try selection.remoteRequest(for: model, key: ""))
            let request = try selection.remoteRequest(for: model, key: "dummy")
            XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer dummy")
            let body = try object(request)
            XCTAssertEqual(body["messages"] as? [[String: String]],
                           [["role": "system", "content": selection.instruction], ["role": "user", "content": text]])
        }
    }

    func testOldCommandFailsAfterUnlinkRebindOrChange() throws {
        let model = try DeepSeek.flash.model()
        let target = try APIShortcut(model: model)
        let saved = try target.encode()
        let id = target.fingerprint
        XCTAssertEqual(try APIShortcut.resolve(saved: saved, label: target.label, fingerprint: id), model)
        XCTAssertThrowsError(try APIShortcut.resolve(saved: saved, label: "different", fingerprint: id))
        XCTAssertEqual(target.label, DeepSeek.base + "\n" + DeepSeek.flash.rawValue)
        XCTAssertThrowsError(try APIShortcut.resolve(saved: "", label: target.label, fingerprint: id))
        XCTAssertThrowsError(try APIShortcut.resolve(saved: APIShortcut(model: model).encode(), label: target.label, fingerprint: id))
        for value in [saved.replacingOccurrences(of: model.name, with: "new-model"),
                      saved.replacingOccurrences(of: "api.deepseek.com", with: "other.invalid"),
                      saved.replacingOccurrences(of: "https", with: "http")] {
            XCTAssertThrowsError(try APIShortcut.resolve(saved: value, label: target.label, fingerprint: id))
        }
        XCTAssertThrowsError(try APIShortcut(model: Model(backend: .ollama, name: "local")))
        XCTAssertThrowsError(try ShortcutTarget(saved: saved))
    }

    func testCommandContainsOnlyQuotedPathAndBinding() throws {
        let model = try Model(backend: .remote, name: "private $(echo ignored)", remoteBase: custom)
        let target = try APIShortcut(model: model)
        let command = target.shellCommand(executable: "/A/B's Tool")
        XCTAssertEqual(command, "'/A/B'\\''s Tool' --ask-api " + target.fingerprint)
        XCTAssertEqual(target.fingerprint.count, 64)
        XCTAssertTrue(target.fingerprint.allSatisfy(\.isHexDigit))
        XCTAssertFalse(command.contains("private"))
        XCTAssertFalse(command.contains("gateway"))
    }
}
