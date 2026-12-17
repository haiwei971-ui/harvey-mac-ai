import AppKit
import Foundation
import HarveyCore

/// The ephemeral host uses the shipping app delegate, menu, window and forms.
/// No real service credentials, API requests, App Intent registration or CLI.
@main
@MainActor
final class PanelCheck {
    static func main() {
        guard Bundle.main.bundleIdentifier == "org.example.harvey-panel-check" else { exit(64) }
        let defaults = UserDefaults.standard
        defaults.set("custom", forKey: "menu.provider")
        defaults.set("https://saved.invalid/v1", forKey: "remote.base")
        defaults.set("saved-model", forKey: "remote.model")
        let delegate = DesktopApplication.delegate
        Task { @MainActor in
            let test = PanelCheck()
            await test.exercise(delegate)
            await test.reopenAndQuit(delegate)
        }
        DesktopApplication.run()
    }

    private func require(_ ok: Bool, _ message: String) {
        if !ok {
            FileHandle.standardError.write(Data(("Panel failure: " + message + "\n").utf8))
            exit(1)
        }
    }

    private func settle() async {
        try? await Task.sleep(for: .milliseconds(350))
    }

    private func activateFromFinder(_ owner: PanelWindow) async {
        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        do {
            let app = try await NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: config)
            require(app.processIdentifier == ProcessInfo.processInfo.processIdentifier, "duplicate process")
        } catch { require(false, "Launch Services failed to reopen the app") }
        await waitForKeyWindow(owner)
    }

    private func waitForKeyWindow(_ owner: PanelWindow) async {
        for _ in 0..<15 {
            if NSApp.isActive && owner.window?.isKeyWindow == true && owner.window?.isVisible == true { return }
            await settle()
        }
        require(false, "app did not acquire focus")
    }

    private func waitForClose(_ owner: PanelWindow) async {
        for _ in 0..<12 {
            await settle()
            if owner.window?.isVisible == false && owner.draft.secret.isEmpty { break }
        }
        require(owner.window != nil, "main panel was released")
        require(owner.window?.isVisible == false, "window remained visible after close")
        require(owner.draft.secret.isEmpty, "draft key was not cleared by close")
        require(NSApp.modalWindow == nil, "modal window after close")
    }

    private func exercise(_ delegate: TextService) async {
        let defaults = UserDefaults.standard
        let owner = delegate.mainPanel
        let draft = owner.draft
        await waitForKeyWindow(owner)
        require(NSApp.activationPolicy() == .regular, "app cannot be found in Dock")
        guard let first = owner.window else { exit(2) }
        require(NSApp.isActive && first.isKeyWindow, "the probe never gained keyboard focus")
        require(first.isVisible && !first.hidesOnDeactivate && !first.isRestorable, "window attributes")
        require(draft.modelName == "saved-model", "read saved model")

        let other = NSWindow(contentRect: NSRect(x: 20, y: 20, width: 300, height: 160),
                             styleMask: [.titled, .closable], backing: .buffered, defer: false)
        other.isReleasedWhenClosed = false
        draft.address = "https://custom.invalid/v1"
        other.makeKeyAndOrderFront(nil)
        await settle()
        require(first.isVisible && !first.isKeyWindow && other.isKeyWindow, "losing focus dismissed the form")
        owner.statusButton?.performClick(nil)
        await waitForKeyWindow(owner)
        require(owner.window === first && draft.address == "https://custom.invalid/v1", "address was reset")
        draft.modelName = "fixture-name"
        other.makeKeyAndOrderFront(nil)
        await settle()
        owner.statusButton?.performClick(nil)
        await waitForKeyWindow(owner)
        require(owner.window === first && draft.modelName == "fixture-name", "model was reset")
        draft.secret = "fixture-never-save"
        other.makeKeyAndOrderFront(nil)
        await settle()
        owner.statusButton?.performClick(nil)
        await waitForKeyWindow(owner)
        require(owner.window === first && draft.secret == "fixture-never-save", "key lost on focus change")
        require(defaults.string(forKey: "remote.base") == "https://saved.invalid/v1" &&
                defaults.string(forKey: "remote.model") == "saved-model", "draft changed saved destination")
        require(!defaults.dictionaryRepresentation().values.contains { ($0 as? String) == "fixture-never-save" },
                "secret written to preferences")
        print("PASS panel retained URL, model and masked key across focus changes with one window")

        // Reproduce leaving the app to copy the next value. Require a real
        // foreground transition, rather than relying only on window flags.
        let workspace = NSWorkspace.shared
        guard let finderURL = workspace.urlForApplication(withBundleIdentifier: "com.apple.finder") else { exit(3) }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        do {
            let finder = try await workspace.openApplication(at: finderURL, configuration: configuration)
            for _ in 0..<12 {
                if finder.isActive && !NSApp.isActive { break }
                await settle()
            }
            require(finder.isActive && !NSApp.isActive, "could not switch to Finder")
        } catch {
            require(false, "could not activate Finder")
        }
        await settle()
        require(first.isVisible && draft.secret == "fixture-never-save", "lost draft in background")
        await activateFromFinder(owner)
        require(first.isKeyWindow && NSApp.isActive && owner.window === first &&
                draft.address == "https://custom.invalid/v1" && draft.modelName == "fixture-name" && draft.secret == "fixture-never-save", "lost draft returning")
        print("PASS background switch to Finder kept the same visible form and all three entries")
        draft.address = "https://custom.invalid/v2"
        require(draft.secret.isEmpty, "key leaked across API paths")
        draft.secret = "fixture-second"
        other.close()
        await settle()
        require(first.isKeyWindow && first.styleMask.contains(.closable), "not ready to close")
        first.performClose(nil)
    }

    // No test variable retains the old NSWindow across these close cycles.
    private func reopenAndQuit(_ delegate: TextService) async {
        let owner = delegate.mainPanel
        let draft = owner.draft
        await waitForClose(owner)
        guard let status = owner.statusButton else { exit(4) }
        let original = owner.window.map(ObjectIdentifier.init)
        for i in 0..<6 {
            if i.isMultiple(of: 2) {
                status.performClick(nil)
                await waitForKeyWindow(owner)
            } else {
                await activateFromFinder(owner)
            }
            require(owner.window.map(ObjectIdentifier.init) == original, "window was destroyed")
            require(draft.address == "https://custom.invalid/v2" && draft.modelName == "fixture-name" &&
                    draft.secret.isEmpty, "reopen did not restore just non-secret fields")
            require(NSApp.modalWindow == nil && NSApp.windows.filter {
                $0.title == "Harvey Mac AI" && $0.isVisible
            }.count == 1, "modal or duplicate main window")
            draft.secret = "dummy"
            owner.window?.performClose(nil)
            await waitForClose(owner)
            print("PASS reopen cycle \(i+1)")
        }
        print("PASS six red-button closes and reopens via status item and Launch Services")
        draft.secret = "fixture-third"
        draft.useOpenAI()
        require(draft.address == "https://api.openai.com/v1" && draft.modelName == "gpt-5.4-mini" &&
                draft.secret.isEmpty, "OpenAI preset did not isolate credentials")
        print("PASS explicit close and destination change clear secrets, reopen retains fields, OpenAI fills both")

        guard let menu = NSApp.mainMenu?.items.first?.submenu,
              let index = menu.items.firstIndex(where: { $0.keyEquivalent == "q" }) else { exit(5) }
        _ = NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification,
                                                    object: NSApp, queue: .main) { _ in
            print("PASS Quit menu terminated the app with all windows closed")
            fflush(stdout)
        }
        menu.performActionForItem(at: index)
        try? await Task.sleep(for: .seconds(4))
        require(false, "quit command did not end the process")
    }
}
