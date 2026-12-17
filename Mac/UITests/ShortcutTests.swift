import AppIntentsTesting
import XCTest

final class ShortcutTests: XCTestCase {
    @MainActor
    func testDiscoverAndAskAfterRelaunch() async throws {
        let app = XCUIApplication()
        for prompt in ["第一问", "第二问"] {
            app.launch()
            let definitions = IntentDefinitions(bundleIdentifier: "io.github.haiwei971-ui.harvey-mac-ai")
            let result = try await definitions.intents["AskLocalModelIntent"]
                .makeIntent(question: prompt).run()
            let text: String = try result.value
            XCTAssertEqual(text, "这是本地测试。")
            app.terminate()
        }
    }
}
