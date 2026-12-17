import XCTest

final class ShortcutTests: XCTestCase {
    #if HARVEY_DISPOSABLE_MAC
    // Only run on a disposable CI desktop. This opens an empty shortcut editor.
    @MainActor
    func testActionInShortcuts() throws {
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
        let question = shortcuts.buttons.matching(
            NSPredicate(format: "label CONTAINS %@", "Question")
        ).firstMatch
        guard question.waitForExistence(timeout: 10) else {
            print(shortcuts.debugDescription.prefix(3100))
            XCTFail("Action is missing the Question parameter")
            return
        }
        question.click()
        shortcuts.typeText("local test")
        shortcuts.typeKey(.return, modifierFlags: [])
        print("PASS added the action and edited the Question parameter")
        if #available(macOS 27, *) {
            print("Discovery only on macOS 27. Full execution requires a signing team.")
            return
        }
        let run = shortcuts.buttons["Run"].firstMatch
        XCTAssertTrue(run.waitForExistence(timeout: 6))
        run.click()
        Thread.sleep(forTimeInterval: 3)
        if shortcuts.sheets.firstMatch.exists {
            for item in shortcuts.sheets.staticTexts.allElementsBoundByIndex {
                print("Shortcuts message", item.value as? String ?? item.label)
            }
            XCTFail("Shortcuts presented a sheet while executing the action")
            return
        }
        print(shortcuts.debugDescription.prefix(3400))
    }
    #endif
}
