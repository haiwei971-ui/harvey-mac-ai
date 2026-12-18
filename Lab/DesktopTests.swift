import XCTest
import AppKit

final class LabUITests: XCTestCase {
    @MainActor func testConsentAndWindow() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        let window = app.windows.firstMatch
        let picker = app.popUpButtons.firstMatch
        XCTAssertTrue(window.waitForExistence(timeout: 10))
        XCTAssertTrue(picker.waitForExistence(timeout: 10))
        func picture(_ name: String) {
            let file = XCTAttachment(data: window.screenshot().pngRepresentation, uniformTypeIdentifier: "public.png")
            file.name = "HarveyLab-" + name
            file.lifetime = .keepAlways
            add(file)
        }
        func select(_ text: String) {
            picker.click()
            let item = app.menuItems[text].firstMatch
            XCTAssertTrue(item.waitForExistence(timeout: 5), text)
            item.click()
        }
        picture("start")
        select("只有千问")
        let install = app.buttons["change-安装国行区码组件"].firstMatch
        XCTAssertTrue(install.waitForExistence(timeout: 4))
        XCTAssertTrue(install.isEnabled)
        picture("review")
        install.click()
        let approve = app.buttons["authorize"].firstMatch
        XCTAssertTrue(approve.waitForExistence(timeout: 5))
        XCTAssertFalse(approve.isEnabled)
        let consent = app.checkBoxes["consent"].firstMatch
        XCTAssertTrue(consent.waitForExistence(timeout: 4))
        consent.click()
        XCTAssertTrue(approve.isEnabled)
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(approve.waitForNonExistence(timeout: 5))
        install.click()
        XCTAssertTrue(approve.waitForExistence(timeout: 5))
        XCTAssertFalse(approve.isEnabled)
        print("PASS cancel did not carry consent to another sheet")
        consent.click()
        approve.click()
        XCTAssertTrue(approve.waitForNonExistence(timeout: 4))
        app.typeKey("w", modifierFlags: .command)
        XCTAssertTrue(app.buttons["继续等待"].waitForExistence(timeout: 3))
        XCTAssertTrue(window.exists)
        app.buttons["继续等待"].click()
        XCTAssertTrue(app.staticTexts["模拟授权已取消"].waitForExistence(timeout: 12))
        print("PASS busy close keeps progress visible without a modal loop")
        select("已开启 ChatGPT")
        XCTAssertTrue(app.checkBoxes.firstMatch.waitForExistence(timeout: 3))
        XCTAssertEqual(app.checkBoxes.count, 2)
        app.checkBoxes.element(boundBy: 0).click()
        app.checkBoxes.element(boundBy: 1).click()
        picture("acceptance")
        app.typeKey("w", modifierFlags: .command)
        XCTAssertTrue(window.waitForNonExistence(timeout: 5))
        app.typeKey("1", modifierFlags: .command)
        XCTAssertTrue(window.waitForExistence(timeout: 5))
        XCTAssertFalse(app.checkBoxes.firstMatch.exists)
        XCTAssertFalse(install.exists)
        print("PASS actual close and Command-1 reopen discarded manual acceptance")
        app.typeKey("q", modifierFlags: .command)
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 5))
    }
}
