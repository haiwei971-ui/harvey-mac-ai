import AppIntentsTesting
import XCTest

final class ShortcutTests: XCTestCase {
    // Only run on a disposable CI desktop. This opens an empty shortcut editor.
    @MainActor
    func testActionInShortcuts() throws {
        guard ProcessInfo.processInfo.environment["HARVEY_DISPOSABLE_MAC"] == "1" else {
            throw XCTSkip("Requires the disposable Shortcuts desktop")
        }
        let app = XCUIApplication()
        app.launch()
        let shortcuts = XCUIApplication(bundleIdentifier: "com.apple.shortcuts")
        shortcuts.launch()
        let next = shortcuts.buttons["Continue"].firstMatch
        if next.waitForExistence(timeout: 4) { next.click() }
        shortcuts.typeKey("n", modifierFlags: .command)
        let search = shortcuts.searchFields.firstMatch
        guard search.waitForExistence(timeout: 12) else {
            XCTFail("Shortcut editor search field unavailable")
            print(shortcuts.debugDescription.prefix(6500))
            return
        }
        search.click()
        search.typeText("Ask Local Model")
        let action = shortcuts.descendants(matching: .any).matching(
            NSPredicate(format: "label == %@ OR title == %@", "Ask Local Model", "Ask Local Model")
        ).firstMatch
        guard action.waitForExistence(timeout: 15) else {
            XCTFail("Missing Ask Local Model in the action picker")
            print(shortcuts.debugDescription.prefix(9500))
            return
        }
        print("PASS Shortcuts action picker discovered Ask Local Model")
        action.doubleClick()
        Thread.sleep(forTimeInterval: 1)
        print(shortcuts.debugDescription.prefix(8500))
    }

    // AppIntentsTesting requires both targets signed by the same development team.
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
