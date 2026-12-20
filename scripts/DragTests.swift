import AppKit
import XCTest

// Compiled only for the disposable desktop fixture. Only synthetic files
// directly beneath our own random temporary directory are used as drag targets.
final class DragTests: XCTestCase {
    @MainActor func testDragAfterClose() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        let window = app.windows.firstMatch
        XCTAssertTrue(window.waitForExistence(timeout: 12))
        let before = window.frame
        let title = window.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: before.width * 0.65, dy: 15))
        title.click(forDuration: 0.4, thenDragTo: title.withOffset(CGVector(dx: 60, dy: 10)))
        XCTAssertGreaterThan(abs(window.frame.minX - before.minX), 15)
        print("PASS dragged the main window")
        app.typeKey("w", modifierFlags: .command)
        XCTAssertTrue(window.waitForNonExistence(timeout: 6))

        try moveOne("AfterClose")
        app.activate()
        app.typeKey("q", modifierFlags: .command)
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 6))
        try moveOne("AfterQuit")
    }

    @MainActor private func moveOne(_ name: String) throws {
        let fm = FileManager.default
        let id = "HarveyDrag-" + UUID().uuidString.prefix(8)
        let folder = fm.temporaryDirectory.appendingPathComponent(id)
        let target = folder.appendingPathComponent("DropHere")
        try fm.createDirectory(at: target, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: folder) }
        // Give each phase a fresh folder and equal drag distance. A move out of
        // a shared list changes row spacing and can leave the next row selected.
        for label in [name, "Buffer1", "Buffer2", "Buffer3", "Buffer4"] {
            try Data(label.utf8).write(to: folder.appendingPathComponent(label + ".txt"))
        }
        let finder = XCUIApplication(bundleIdentifier: "com.apple.finder")
        XCTAssertTrue(NSWorkspace.shared.open(folder))
        let files = finder.windows[id].firstMatch
        XCTAssertTrue(files.waitForExistence(timeout: 12))
        finder.activate()
        finder.typeKey("2", modifierFlags: .command)
        RunLoop.current.run(until: Date().addingTimeInterval(1))
        func row(_ name: String) -> XCUIElement {
            let names = [name, name + ".txt"]
            let match = NSPredicate(format: "value IN %@ OR label IN %@ OR title IN %@ OR identifier IN %@",
                                    names, names, names, names)
            return files.descendants(matching: .any).matching(match).firstMatch
        }
        let source = row(name)
        let dest = row("DropHere")
        guard source.waitForExistence(timeout: 7), dest.waitForExistence(timeout: 7) else {
            print(files.debugDescription.split(separator: "\n").filter {
                $0.contains("After") || $0.contains("DropHere") || $0.contains("Outline,") ||
                $0.contains("Alert,") || $0.contains("Sheet,") || $0.contains("Dialog,")
            }.joined(separator: "\n").prefix(2400))
            XCTFail("Finder did not expose both fixture rows")
            return
        }
        print("Finder fixture from \(source.frame) to \(dest.frame)")
        let start = source.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.5))
        let end = dest.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.5))
        // Leave time for Finder to recognize the folder before releasing.
        // Still perform exactly one gesture and check the real file move.
        XCTAssertTrue(source.isHittable && dest.isHittable)
        start.click(forDuration: 0.4, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.35)
        let moved = target.appendingPathComponent(name + ".txt")
        let deadline = Date().addingTimeInterval(6)
        while !fm.fileExists(atPath: moved.path) && Date() < deadline {
            RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        }
        if !fm.fileExists(atPath: moved.path) {
            let screenshot = XCTAttachment(screenshot: files.screenshot())
            screenshot.name = "HarveyLab-finder" + name
            screenshot.lifetime = .keepAlways
            add(screenshot)
        }
        XCTAssertFalse(fm.fileExists(atPath: folder.appendingPathComponent(name + ".txt").path))
        XCTAssertEqual(try Data(contentsOf: moved), Data(name.utf8))
        print("PASS Finder moved a temporary file \(name)")
        finder.typeKey("w", modifierFlags: .command)
    }
}
