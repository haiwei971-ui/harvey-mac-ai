import Foundation
import XCTest
@testable import HarveyCore

final class HarveyCoreTests: XCTestCase {
    func testLoopbackIsFixedAndNeverCarriesKey() throws {
        for (backend, port) in [(Backend.ollama, 11434), (.studio, 1234)] {
            let model = try Model(backend: backend, name: "example", remoteBase: "https://unused.invalid")
            let request = try model.request(prompt: "你好", key: "test-only")
            XCTAssertEqual(request.url?.absoluteString, "http://127.0.0.1:\(port)/v1/chat/completions")
            XCTAssertNil(request.value(forHTTPHeaderField: "Authorization"))
            XCTAssertEqual(request.httpMethod, "POST")
        }
    }

    func testNoHistoryCrossesRequests() throws {
        let model = try Model(backend: .ollama, name: "demo")
        _ = try model.request(prompt: "private first turn")
        let body = try XCTUnwrap(model.request(prompt: "第二次提问").httpBody)
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: body) as? [String: Any])
        XCTAssertEqual(object["messages"] as? [[String: String]], [["role": "user", "content": "第二次提问"]])
        XCTAssertEqual(object["stream"] as? Bool, false)
        XCTAssertEqual(object["model"] as? String, "demo")
    }

    func testExplicitRemoteKeyAndNormalizedPath() throws {
        let model = try Model(backend: .remote, name: "demo", remoteBase: "https://EXAMPLE.com:443/api/v1/")
        XCTAssertEqual(model.base.absoluteString, "https://example.com/api/v1")
        let request = try model.request(prompt: "hello", key: "unit-only")
        XCTAssertEqual(request.url?.absoluteString, "https://example.com/api/v1/chat/completions")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer unit-only")
        XCTAssertThrowsError(try model.request(prompt: "hello", key: "invalid\r\nfield"))
    }

    func testRemoteRejectsAmbiguousBases() {
        for base in ["", "http://example.com", "https://user@example.com", "https://example.com?key=x",
                     "https://example.com/#part", "https://example.com/v1/chat/completions",
                     "https://example.com/../a", "https://example.com/%2e", "https://example.com:65536"] {
            XCTAssertThrowsError(try Model.remoteURL(base), base)
        }
    }

    func testInvalidModelAndCloudAliases() {
        for name in ["", "   ", "cloud-model:cloud", "model-cloud", "a\nb"] {
            XCTAssertThrowsError(try Model(backend: .ollama, name: name), name)
        }
    }

    func testPromptSizeCountsUTF8Bytes() throws {
        let model = try Model(backend: .studio, name: "demo")
        XCTAssertThrowsError(try model.request(prompt: "\n  "))
        XCTAssertThrowsError(try model.request(prompt: String(repeating: "中", count: 22000)))
        XCTAssertNoThrow(try model.request(prompt: String(repeating: "a", count: 65536)))
    }

    func testSuccess() throws {
        try Chat.check(status: 200)
        let sample = Data(#"{"choices":[{"message":{"content":"  你好  "}}]}"#.utf8)
        XCTAssertEqual(try Chat.decode(sample), "你好")
    }

    func testMalformedAndEmptyRepliesFail() {
        for sample in ["garbage", "{}", #"{"choices":[]}"#, #"{"choices":[{"message":{"content":" "}}]}"#] {
            XCTAssertThrowsError(try Chat.decode(Data(sample.utf8))) { error in
                XCTAssertEqual(error as? HarveyError, .malformed)
            }
        }
    }

    func testOversizedReplyFails() {
        XCTAssertThrowsError(try Chat.decode(Data(repeating: 0, count: Chat.maxBytes + 1))) { error in
            XCTAssertEqual(error as? HarveyError, .tooLarge)
        }
    }

    func testStatusHandling() {
        for status in [301, 302, 307, 308, 400, 401, 429, 500] {
            XCTAssertThrowsError(try Chat.check(status: status)) { error in
                XCTAssertEqual(error as? HarveyError, status < 400 ? .redirect : .http(status))
            }
        }
    }

    func testCheckNeverEchoesModelText() {
        let sample = LocalCheck(backend: .ollama, answer: "机密测试标记secret-example", milliseconds: 12)
        XCTAssertTrue(sample.hasHan)
        XCTAssertTrue(sample.report.contains("service=ollama"))
        XCTAssertTrue(sample.report.contains("time_ms=12"))
        XCTAssertFalse(sample.report.contains("secret-example"))
        XCTAssertFalse(sample.report.contains("机密测试标记"))
        XCTAssertFalse(sample.report.contains(LocalCheck.prompt))
    }

    func testEnglishOnlyIsNotChineseSuccess() {
        let sample = LocalCheck(backend: .studio, answer: "fruit 🍌", milliseconds: 3)
        XCTAssertFalse(sample.hasHan)
        XCTAssertTrue(sample.report.contains("han=no"))
    }

    func testLocalCheckRejectsRemoteBeforeRequest() async throws {
        let model = try Model(backend: .remote, name: "test", remoteBase: "https://example.invalid/v1")
        do {
            _ = try await LocalCheck.run(model)
            XCTFail("unexpected remote request")
        } catch {
            XCTAssertEqual(error as? HarveyError, .badEndpoint)
        }
    }
}
