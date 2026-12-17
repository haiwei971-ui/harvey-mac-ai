import XCTest
@testable import HarveyCore

final class ShortcutTargetTests: XCTestCase {
    func testPinnedModelSurvivesReload() throws {
        for backend in [Backend.ollama, .studio] {
            let pin = try ShortcutTarget(backend: backend, name: "  模型/abc:1  ")
            let saved = try pin.encode()
            let restored = try ShortcutTarget(saved: saved)
            XCTAssertEqual(restored.model, pin.model)
            XCTAssertEqual(restored.model.name, "模型/abc:1")
            XCTAssertEqual(restored.model.base.absoluteString, backend.localBase)
            let fields = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(saved.utf8)) as? [String: String])
            XCTAssertEqual(fields, ["backend": backend.rawValue, "name": "模型/abc:1"])
        }
    }

    func testCannotPinRemoteOrCloudModel() {
        XCTAssertThrowsError(try ShortcutTarget(backend: .remote, name: "abc"))
        for saved in ["", "[]", "invalid", #"{"backend":"ollama","name":" "}"#,
                      #"{"backend":"remote","name":"a","remoteBase":"https://example.org"}"#,
                      #"{"backend":"ollama","name":"test:cloud"}"#,
                      #"{"backend":"ollama","name":"test-cloud"}"#,
                      #"{"backend":"localhost","name":"a"}"#] {
            XCTAssertThrowsError(try ShortcutTarget(saved: saved))
        }
    }

    func testCannotInjectURLOrKey() throws {
        let selection = #"{"backend":"lm-studio","name":"demo","base":"https://example.org","key":"ignored"}"#
        let model = try ShortcutTarget(saved: selection).model
        let request = try model.request(prompt: "你好")
        XCTAssertEqual(request.url?.absoluteString, "http://127.0.0.1:1234/v1/chat/completions")
        XCTAssertNil(request.value(forHTTPHeaderField: "Authorization"))
    }

    func testCommandQuotesPathsAndDoesNotEmbedTheQuestion() {
        let path = "/Users/A's Mac/$(echo hi)/HarveyMacAI"
        XCTAssertEqual(ShortcutTarget.shellCommand(executable: path),
                       #"'/Users/A'\''s Mac/$(echo hi)/HarveyMacAI' --shortcut"#)
    }

    func testCancelledActionDoesNotSubmitQuestion() async throws {
        let target = try ShortcutTarget(backend: .ollama, name: "demo")
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await target.ask("中文")
        }
        do {
            _ = try await task.value
            XCTFail("Cancelled shortcut returned an answer")
        } catch is CancellationError { }
    }
}
