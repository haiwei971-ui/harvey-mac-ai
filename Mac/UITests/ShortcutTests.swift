import XCTest

final class ShortcutTests: XCTestCase {
    #if HARVEY_DISPOSABLE_MAC
    // Only run on a disposable CI desktop. This opens an empty shortcut editor.
    @MainActor
    func testActionInShortcuts() throws {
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
    #endif
}
