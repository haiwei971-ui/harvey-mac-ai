import XCTest
import AppKit

final class LabUITests: XCTestCase {
    @MainActor func testSetupWindow() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--mainland-read-only", "--setup-view"]
        app.launch()
        XCTAssertTrue(app.buttons["siri-home"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["blocked-setup"].exists)
        XCTAssertFalse(app.buttons["direct-setup"].exists)
        XCTAssertFalse(app.buttons["external-models"].exists)
        XCTAssertFalse(app.buttons["change-刷新当前用户的智能服务"].exists)
        let siri = app.popUpButtons["trial-siri"].firstMatch
        siri.click()
        app.menuItems["只有千问"].firstMatch.click()
        let guidance = app.staticTexts["trial-guidance"].firstMatch
        XCTAssertTrue(guidance.waitForExistence(timeout: 4))
        XCTAssertTrue((guidance.label + String(describing: guidance.value ?? "")).contains("Not Now"))
        XCTAssertFalse(app.buttons["direct-setup"].exists)
        XCTAssertTrue(app.buttons["trial-notes"].exists)
        let initial = app.popUpButtons["trial-compose"].firstMatch
        initial.click()
        app.menuItems["Qwen（千问）"].firstMatch.click()
        XCTAssertFalse(app.buttons["trial-choice"].exists)
        XCTAssertFalse(app.staticTexts["trial-confirmed"].exists)
        siri.click()
        app.menuItems["已开启 ChatGPT"].firstMatch.click()
        XCTAssertTrue(app.buttons["trial-notes"].waitForExistence(timeout: 4))
        let composer = app.popUpButtons["trial-compose"].firstMatch
        composer.click()
        app.menuItems["Qwen（千问）"].firstMatch.click()
        XCTAssertFalse(app.checkBoxes["trial-compose-result"].exists)
        XCTAssertFalse(app.staticTexts["trial-confirmed"].exists)
        app.typeKey("q", modifierFlags: .command)
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 5))
        print("PASS standalone setup window blocks Qwen onboarding and service restart")
    }

    @MainActor func testChoiceReview() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--choice-fixture", "--setup-view"]
        app.launch()
        let siri = app.popUpButtons["trial-siri"].firstMatch
        XCTAssertTrue(siri.waitForExistence(timeout: 10))
        siri.click()
        app.menuItems["只有千问"].firstMatch.click()
        let composer = app.popUpButtons["trial-compose"].firstMatch
        XCTAssertTrue(composer.waitForExistence(timeout: 5))
        composer.click()
        app.menuItems["Qwen（千问）"].firstMatch.click()
        let choice = app.buttons["trial-choice"].firstMatch
        XCTAssertTrue(choice.waitForExistence(timeout: 5))
        choice.click()
        let consent = app.checkBoxes["trial-consent"].firstMatch
        let confirm = app.buttons["trial-confirm"].firstMatch
        XCTAssertTrue(consent.waitForExistence(timeout: 5))
        XCTAssertFalse(confirm.isEnabled)
        consent.click()
        app.buttons["trial-cancel"].firstMatch.click()
        XCTAssertTrue(consent.waitForNonExistence(timeout: 5))
        choice.click()
        XCTAssertTrue(consent.waitForExistence(timeout: 5))
        XCTAssertFalse(confirm.isEnabled)
        consent.click()
        confirm.click()
        let restore = app.buttons["还原千问偏好"].firstMatch
        XCTAssertTrue(restore.waitForExistence(timeout: 6))
        XCTAssertFalse(app.staticTexts["trial-confirmed"].exists)
        restore.click()
        XCTAssertTrue(consent.waitForExistence(timeout: 5))
        XCTAssertFalse(confirm.isEnabled)
        consent.click()
        confirm.click()
        XCTAssertTrue(choice.waitForNonExistence(timeout: 6))
        XCTAssertTrue(siri.waitForExistence(timeout: 6))
        XCTAssertFalse(choice.exists)
        XCTAssertFalse(app.staticTexts["trial-confirmed"].exists)
        app.typeKey("q", modifierFlags: .command)
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 5))
        print("PASS standalone choice and restore, separate confirmations and no automatic acceptance")
    }

    @MainActor func testRestartReview() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--mainland-read-only", "--setup-view"]
        app.launch()
        let save = app.buttons["save-review"].firstMatch
        let forget = app.buttons["forget-review"].firstMatch
        XCTAssertTrue(app.buttons["siri-home"].waitForExistence(timeout: 10))
        if forget.exists { forget.click() }
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        save.click()
        XCTAssertTrue(forget.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["direct-setup"].exists)
        app.typeKey("q", modifierFlags: .command)
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 5))

        // Simulate another boot using the same disposable fixture container.
        app.launchArguments = ["--later-boot", "--setup-view"]
        app.launch()
        let picker = app.popUpButtons["trial-siri"].firstMatch
        XCTAssertTrue(picker.waitForExistence(timeout: 10))
        let summary = app.staticTexts["restart-summary"].firstMatch
        let information = summary.label + String(describing: summary.value ?? "")
        XCTAssertTrue(information.contains("已检测到重启") && information.contains("标记已解除"))
        XCTAssertFalse(app.buttons["direct-setup"].exists)
        XCTAssertFalse(app.staticTexts["trial-confirmed"].exists)
        XCTAssertFalse(app.buttons["trial-choice"].exists)
        picker.click()
        app.menuItems["可设置 ChatGPT"].firstMatch.click()
        XCTAssertTrue(app.buttons["direct-setup"].waitForExistence(timeout: 5))
        picker.click()
        app.menuItems["已开启 ChatGPT"].firstMatch.click()
        let composer = app.popUpButtons["trial-compose"].firstMatch
        XCTAssertTrue(composer.waitForExistence(timeout: 5))
        composer.click()
        app.menuItems["Write with Siri"].firstMatch.click()
        XCTAssertTrue(app.buttons["classic-settings"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.checkBoxes["trial-compose-result"].exists)
        XCTAssertFalse(app.staticTexts["trial-confirmed"].exists)
        composer.click()
        app.menuItems["ChatGPT"].firstMatch.click()
        let answer = app.checkBoxes["trial-siri-result"].firstMatch
        let draft = app.checkBoxes["trial-compose-result"].firstMatch
        XCTAssertTrue(answer.waitForExistence(timeout: 5))
        answer.click()
        XCTAssertFalse(app.staticTexts["trial-confirmed"].exists)
        XCTAssertTrue(draft.waitForExistence(timeout: 5))
        draft.click()
        XCTAssertTrue(app.staticTexts["trial-confirmed"].waitForExistence(timeout: 5))
        forget.click()
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        app.typeKey("q", modifierFlags: .command)
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 5))
        print("PASS simulated new boot, fresh provider selection, classic review, both result controls and checkpoint removal")
    }

    // Use the real app button on the disposable hosted desktop. Never inspect
    // an account, interact with a provider sheet, or interpret opening as setup.
    @MainActor func testSettingsNavigation() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--mainland-read-only", "--setup-view"]
        app.launch()
        let home = app.buttons["siri-home"].firstMatch
        XCTAssertTrue(home.waitForExistence(timeout: 10))
        let settings = XCUIApplication(bundleIdentifier: "com.apple.systempreferences")
        XCTAssertFalse(app.buttons["direct-setup"].exists)
        home.click()
        XCTAssertTrue(settings.wait(for: .runningForeground, timeout: 10))
        app.activate()
        XCTAssertTrue(home.waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["trial-confirmed"].exists)
        app.typeKey("q", modifierFlags: .command)
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 5))
        print("PASS settings navigation observation completed, no provider activation attempted")
    }

    @MainActor func testNativePreference() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--partner-fixture"]
        app.launch()
        let picker = app.popUpButtons["observation"].firstMatch
        XCTAssertTrue(picker.waitForExistence(timeout: 10))
        picker.click()
        app.menuItems["只有千问"].firstMatch.click()
        let choose = app.buttons["change-尝试选择系统 ChatGPT"].firstMatch
        let restore = app.buttons["change-还原千问偏好"].firstMatch
        let composer = app.popUpButtons["composer"].firstMatch
        XCTAssertTrue(composer.waitForExistence(timeout: 5))
        XCTAssertFalse(choose.exists)
        composer.click()
        app.menuItems["Qwen（千问）"].firstMatch.click()
        XCTAssertTrue(choose.waitForExistence(timeout: 4))
        XCTAssertFalse(restore.exists)
        let authorize = app.buttons["authorize"].firstMatch
        func approve(_ action: XCUIElement, _ step: String) {
            XCTAssertTrue(action.wait(for: \.isEnabled, toEqual: true, timeout: 5), step + " is not enabled")
            XCTAssertTrue(action.wait(for: \.isHittable, toEqual: true, timeout: 5), step + " is not clickable")
            action.click()
            XCTAssertTrue(authorize.waitForExistence(timeout: 4), step + " did not open confirmation")
            XCTAssertFalse(authorize.isEnabled)
            app.checkBoxes["consent"].firstMatch.click()
            XCTAssertTrue(authorize.isEnabled)
            authorize.click()
            XCTAssertTrue(authorize.waitForNonExistence(timeout: 4))
            print("PASS confirmed " + step)
        }
        approve(choose, "provider selection")
        XCTAssertTrue(restore.waitForExistence(timeout: 5))
        XCTAssertFalse(choose.exists)
        XCTAssertFalse(app.staticTexts["native-pass"].exists)
        approve(restore, "provider rollback")
        XCTAssertTrue(restore.waitForNonExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["native-pass"].exists)
        app.typeKey("q", modifierFlags: .command)
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 5))
        print("PASS native preference fixture required separate confirmation and restored Qwen without acceptance")
    }

    @MainActor func testStaleSession() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--cache-mismatch"]
        app.launch()
        let picker = app.popUpButtons["observation"].firstMatch
        XCTAssertTrue(picker.waitForExistence(timeout: 10))
        let reload = app.buttons["change-刷新当前用户的智能服务"].firstMatch
        XCTAssertFalse(reload.exists)
        picker.click()
        app.menuItems["只有千问"].firstMatch.click()
        XCTAssertTrue(reload.waitForExistence(timeout: 4))
        XCTAssertFalse(app.buttons["change-安装国行区码组件"].exists)
        reload.click()
        let approve = app.buttons["authorize"].firstMatch
        XCTAssertTrue(approve.waitForExistence(timeout: 4))
        XCTAssertFalse(approve.isEnabled)
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(approve.waitForNonExistence(timeout: 4))
        reload.click()
        XCTAssertTrue(approve.waitForExistence(timeout: 4))
        app.checkBoxes["consent"].firstMatch.click()
        XCTAssertTrue(approve.isEnabled)
        approve.click()
        let result = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@", "缓存仍指向大陆。请勿", "缓存仍指向大陆。请勿")).firstMatch
        XCTAssertTrue(result.waitForExistence(timeout: 10))
        XCTAssertFalse(app.staticTexts["native-pass"].exists)
        picker.click()
        app.menuItems["只有千问"].firstMatch.click()
        XCTAssertTrue(app.popUpButtons["composer"].waitForExistence(timeout: 4))
        XCTAssertFalse(reload.exists)
        app.typeKey("q", modifierFlags: .command)
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 5))
        print("PASS stale user session requires confirmation, cannot repeat or verify ChatGPT")
    }

    @MainActor func testMainlandReadOnly() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--mainland-read-only"]
        app.launch()
        let picker = app.popUpButtons.firstMatch
        XCTAssertTrue(picker.waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["model-limit"].waitForExistence(timeout: 4))
        let next = app.staticTexts["next-step"].firstMatch
        XCTAssertTrue(next.waitForExistence(timeout: 4))
        let message = next.label + String(describing: next.value ?? "")
        XCTAssertTrue(message.contains("偏好已是 ChatGPT") && message.contains("设备销售区"))
        XCTAssertFalse(app.buttons["native-setup"].exists)
        picker.click()
        app.menuItems["只有千问"].firstMatch.click()
        let proofread = app.popUpButtons["proofread"].firstMatch
        XCTAssertTrue(proofread.waitForExistence(timeout: 5))
        let composer = app.popUpButtons["composer"].firstMatch
        XCTAssertTrue(composer.waitForExistence(timeout: 3))
        XCTAssertTrue(next.exists)
        XCTAssertTrue((next.label + String(describing: next.value ?? "")).contains("标为不可用"))
        XCTAssertFalse(app.buttons["change-安装国行区码组件"].exists)
        XCTAssertFalse(app.buttons["change-刷新当前用户的智能服务"].exists)
        XCTAssertFalse(app.buttons["authorize"].exists)
        let sample = app.buttons["copy-sample"].firstMatch
        XCTAssertTrue(sample.waitForExistence(timeout: 3))
        XCTAssertTrue(sample.wait(for: \.isHittable, toEqual: true, timeout: 4))
        sample.click()
        for result in ["提示选区过短", "返回结果"] {
            XCTAssertTrue(proofread.wait(for: \.isHittable, toEqual: true, timeout: 4))
            proofread.click()
            let choice = app.menuItems[result].firstMatch
            XCTAssertTrue(choice.waitForExistence(timeout: 4))
            choice.click()
            XCTAssertFalse(app.checkBoxes.firstMatch.exists)
        }
        XCTAssertTrue(composer.wait(for: \.isHittable, toEqual: true, timeout: 4))
        composer.click()
        app.menuItems["Qwen（千问）"].firstMatch.click()
        let provider = app.staticTexts["compose-hint"].firstMatch
        XCTAssertTrue((provider.label + String(describing: provider.value ?? "")).contains("创作入口显示千问"))
        XCTAssertFalse(app.buttons["change-尝试选择系统 ChatGPT"].exists)
        let verdict = app.staticTexts["native-verdict"].firstMatch
        XCTAssertTrue((verdict.label + String(describing: verdict.value ?? "")).contains("Siri 和创作均显示千问"))
        XCTAssertFalse(app.buttons["change-刷新当前用户的智能服务"].exists)
        XCTAssertFalse(app.buttons["native-setup"].exists)
        XCTAssertTrue((next.label + String(describing: next.value ?? "")).contains("Not Now"))
        print("PASS CH/A Qwen conflict suppresses setup and service refresh")
        let picture = XCTAttachment(data: app.windows.firstMatch.screenshot().pngRepresentation, uniformTypeIdentifier: "public.png")
        picture.name = "HarveyLab-mainland"
        picture.lifetime = .keepAlways
        add(picture)
        app.buttons["native-editor"].firstMatch.click()
        let native = app.windows["macOS 写作工具"].firstMatch
        XCTAssertTrue(native.waitForExistence(timeout: 4))
        XCTAssertTrue(native.buttons["native-panel"].firstMatch.exists)
        app.typeKey("w", modifierFlags: .command)
        XCTAssertTrue(native.waitForNonExistence(timeout: 4))
        XCTAssertFalse(app.buttons["gpt-workspace"].exists)
        XCTAssertFalse(app.buttons["提问与写作"].exists)
        XCTAssertFalse(app.windows["Harvey · 提问与写作"].exists)
        print("PASS system editor and no alternate entry points")
        picker.click()
        app.menuItems["已开启 ChatGPT"].firstMatch.click()
        XCTAssertTrue(app.checkBoxes.firstMatch.waitForExistence(timeout: 3))
        XCTAssertFalse(proofread.exists)
        XCTAssertEqual(app.checkBoxes.count, 2)
        for i in 0..<2 { XCTAssertEqual(String(describing: app.checkBoxes.element(boundBy: i).value ?? ""), "0") }
        XCTAssertTrue(app.buttons["open-notes"].firstMatch.exists)
        XCTAssertFalse(app.buttons["native-editor"].exists)
        XCTAssertFalse(app.checkBoxes.element(boundBy: 1).isEnabled)
        composer.click()
        app.menuItems["Write with Siri"].firstMatch.click()
        XCTAssertFalse(app.checkBoxes.element(boundBy: 1).isEnabled)
        XCTAssertFalse(app.staticTexts["native-pass"].exists)
        print("PASS Write with Siri cannot attest Compose with ChatGPT")
        composer.click()
        app.menuItems["ChatGPT"].firstMatch.click()
        app.checkBoxes.element(boundBy: 1).click()
        XCTAssertEqual(String(describing: app.checkBoxes.element(boundBy: 1).value ?? ""), "1")
        XCTAssertFalse(app.staticTexts["native-pass"].exists)
        app.checkBoxes.element(boundBy: 0).click()
        XCTAssertTrue(app.staticTexts["native-pass"].waitForExistence(timeout: 3))
        composer.click()
        app.menuItems["Qwen（千问）"].firstMatch.click()
        let writing = app.checkBoxes.element(boundBy: 1)
        XCTAssertFalse(writing.isEnabled)
        XCTAssertEqual(String(describing: writing.value ?? ""), "0")
        XCTAssertTrue(app.staticTexts["native-incomplete"].waitForExistence(timeout: 3))
        XCTAssertFalse(app.staticTexts["native-pass"].exists)
        print("PASS Compose with Qwen cleared and disabled ChatGPT writing acceptance")
        app.typeKey("r", modifierFlags: .command)
        XCTAssertTrue(app.checkBoxes.firstMatch.waitForNonExistence(timeout: 4))
        app.typeKey("q", modifierFlags: .command)
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 5))
        print("PASS mainland read-only diagnosis and independent proofread result")
    }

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
        app.popUpButtons["composer"].firstMatch.click()
        app.menuItems["ChatGPT"].firstMatch.click()
        app.checkBoxes.element(boundBy: 0).click()
        app.checkBoxes.element(boundBy: 1).click()
        for i in 0..<2 { XCTAssertEqual(String(describing: app.checkBoxes.element(boundBy: i).value ?? ""), "1") }
        XCTAssertTrue(app.staticTexts["native-pass"].waitForExistence(timeout: 3))
        print("PASS fixture actually checked both responses before close")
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
