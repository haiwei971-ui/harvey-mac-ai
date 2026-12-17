import AppKit
import Foundation
import HarveyCore

/// Isolated component check. Exercise the production NSWindow and SwiftUI form
/// without invoking the app launcher, contacting an API or saving a credential.
@main
@MainActor
final class PanelCheck: NSObject, NSApplicationDelegate {
    static func main() {
        guard Bundle.main.bundleIdentifier == "org.example.harvey-panel-check" else { exit(64) }
        let delegate = PanelCheck()
        let app = NSApplication.shared
        // Launch Services can focus a regular test host without a physical
        // status-item click. Only the fixture uses this activation policy.
        app.setActivationPolicy(.regular)
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        Task { @MainActor in
            await exercise()
            exit(0)
        }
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

    private func activateFixture(_ owner: PanelWindow, _ window: NSWindow) async {
        if !NSApp.isActive {
            let config = NSWorkspace.OpenConfiguration()
            config.activates = true
            _ = try? await NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: config)
        }
        for _ in 0..<12 {
            if NSApp.isActive && window.isKeyWindow { break }
            owner.showMainPanel()
            await settle()
        }
        print("Fixture active=\(NSApp.isActive) key=\(window.isKeyWindow) visible=\(window.isVisible) " +
              "canBecomeKey=\(window.canBecomeKeyWindow)")
    }

    private func exercise() async {
        let defaults = UserDefaults.standard
        defaults.set("custom", forKey: "menu.provider")
        defaults.set("https://saved.invalid/v1", forKey: "remote.base")
        defaults.set("saved-model", forKey: "remote.model")
        let owner = PanelWindow(openTextTools: {})
        let draft = owner.draft
        owner.install()
        owner.showMainPanel()
        await settle()
        guard let first = owner.window else { exit(2) }
        await activateFixture(owner, first)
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
        owner.showMainPanel()
        require(owner.window === first && draft.address == "https://custom.invalid/v1", "address was reset")
        draft.modelName = "fixture-name"
        other.makeKeyAndOrderFront(nil)
        await settle()
        owner.showMainPanel()
        require(owner.window === first && draft.modelName == "fixture-name", "model was reset")
        draft.secret = "fixture-never-save"
        other.makeKeyAndOrderFront(nil)
        await settle()
        owner.showMainPanel()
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
        owner.showMainPanel()
        await settle()
        await activateFixture(owner, first)
        require(first.isKeyWindow && NSApp.isActive && owner.window === first &&
                draft.address == "https://custom.invalid/v1" && draft.modelName == "fixture-name" && draft.secret == "fixture-never-save", "lost draft returning")
        print("PASS background switch to Finder kept the same visible form and all three entries")
        draft.address = "https://custom.invalid/v2"
        require(draft.secret.isEmpty, "key leaked across API paths")
        draft.secret = "fixture-second"
        first.close()
        await settle()
        require(owner.window == nil && draft.secret.isEmpty, "close did not clear key")
        owner.showMainPanel()
        await settle()
        require(owner.window != nil && owner.window !== first &&
                draft.address == "https://custom.invalid/v2" && draft.modelName == "fixture-name" &&
                draft.secret.isEmpty, "reopen did not restore just non-secret fields")
        draft.secret = "fixture-third"
        draft.useOpenAI()
        require(draft.address == "https://api.openai.com/v1" && draft.modelName == "gpt-5.4-mini" &&
                draft.secret.isEmpty, "OpenAI preset did not isolate credentials")
        print("PASS explicit close and destination change clear secrets, reopen retains fields, OpenAI fills both")
        owner.window?.close()
        other.close()
    }
}
