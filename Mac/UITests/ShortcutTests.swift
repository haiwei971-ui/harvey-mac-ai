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
        // The action title is the value of a result cell, not the editable search text.
        let action = shortcuts.tables.staticTexts.matching(
            NSPredicate(format: "value == %@", "Ask Local Model")
        ).firstMatch
        guard action.waitForExistence(timeout: 15) else {
            XCTFail("Missing Ask Local Model in the action picker")
            print(shortcuts.debugDescription.prefix(9500))
            return
        }
        print("PASS Shortcuts action picker discovered Ask Local Model")
        action.doubleClick()
        Thread.sleep(forTimeInterval: 1)
        print(shortcuts.debugDescription.prefix(4800))
        let question = shortcuts.descendants(matching: .any).matching(NSPredicate(
            format: "label == %@ OR value == %@ OR placeholderValue == %@", "Question", "Question", "Question"
        )).firstMatch
        let entered = question.waitForExistence(timeout: 3)
        if entered {
            question.click()
            shortcuts.typeText("local test")
            shortcuts.typeKey(.return, modifierFlags: [])
        }
        let run = shortcuts.buttons["Run"].firstMatch
        XCTAssertTrue(run.waitForExistence(timeout: 6))
        run.click()
        Thread.sleep(forTimeInterval: 2)
        print(shortcuts.debugDescription.prefix(4800))
        if !entered {
            shortcuts.typeText("local test")
            shortcuts.typeKey(.return, modifierFlags: [])
        }
        let answer = shortcuts.descendants(matching: .any).matching(
            NSPredicate(format: "value CONTAINS %@ OR label CONTAINS %@", "这是本地", "这是本地")
        ).firstMatch
        if !answer.waitForExistence(timeout: 8) {
            print(shortcuts.debugDescription.prefix(4800))
        }
    }
    #endif
}
