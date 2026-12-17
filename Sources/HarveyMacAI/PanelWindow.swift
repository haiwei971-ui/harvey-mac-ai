import AppKit
import Combine
import SwiftUI
import HarveyCore

/// The menu icon and the form have different lifetimes. Keep uncommitted
/// fields in memory, outside the SwiftUI view tree. Never restore a secret.
@MainActor
final class PanelDraft: ObservableObject {
    @Published var address: String {
        didSet {
            if let origin = keyOrigin, origin != base { secret = "" }
        }
    }
    @Published var modelName: String
    @Published var secret = "" {
        didSet { keyOrigin = secret.isEmpty ? nil : base }
    }
    let didClose = PassthroughSubject<Void, Never>()
    private var keyOrigin: URL?
    private var base: URL? { try? Model.remoteURL(address) }

    init(defaults: UserDefaults = .standard) {
        address = defaults.string(forKey: "remote.base") ?? ""
        modelName = defaults.string(forKey: "remote.model") ?? ""
    }

    func useOpenAI() {
        if base?.absoluteString != Self.openAIBase { secret = "" }
        address = Self.openAIBase
        modelName = "gpt-5.4-mini"
    }

    static let openAIBase = "https://api.openai.com/v1"
}

/// A normal, single-instance window survives app deactivation. The status
/// button always raises the existing editor, even if it was minimized.
@MainActor
final class PanelWindow: NSObject, NSWindowDelegate {
    let draft = PanelDraft()
    private(set) var window: NSWindow?
    private var item: NSStatusItem?
    private let openTextTools: () -> Void
    private var pendingShow = false
    var statusButton: NSStatusBarButton? { item?.button }

    init(openTextTools: @escaping () -> Void) {
        self.openTextTools = openTextTools
        super.init()
    }

    func install() {
        guard item == nil else { return }
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = item.button {
            button.image = NSImage(systemSymbolName: "bubble.left.and.text.bubble.right",
                                   accessibilityDescription: "Harvey Mac AI")
            button.toolTip = "Harvey Mac AI"
            button.target = self
            button.action = #selector(requestShow(_:))
            button.sendAction(on: .leftMouseUp)
        }
        self.item = item
    }

    // Leave the original status-item or reopen event before raising a window.
    // Multiple launch requests in one event cycle still open only one window.
    @objc func requestShow(_ sender: Any?) {
        guard !pendingShow else { return }
        pendingShow = true
        DispatchQueue.main.async { [weak self] in
            guard let self, self.pendingShow else { return }
            self.pendingShow = false
            self.showMainPanel()
        }
    }

    private func showMainPanel() {
        let panel: NSWindow
        if let window {
            panel = window
        } else {
            let view = Panel(draft: draft, openTextTools: openTextTools)
            panel = NSWindow(contentViewController: NSHostingController(rootView: view))
            panel.title = "Harvey Mac AI"
            panel.styleMask = [.titled, .closable, .miniaturizable, .resizable]
            panel.isReleasedWhenClosed = false
            panel.isRestorable = false
            panel.hidesOnDeactivate = false
            panel.collectionBehavior = [.moveToActiveSpace]
            panel.tabbingMode = .disallowed
            panel.setContentSize(NSSize(width: 500, height: 640))
            panel.delegate = self
            panel.center()
            window = panel
        }
        if NSApp.isHidden { NSApp.unhide(nil) }
        if !NSApp.isActive { NSApp.activate() }
        if panel.isMiniaturized { panel.deminiaturize(nil) }
        panel.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        guard let closing = notification.object as? NSWindow, closing === window else { return }
        // Do not release a window or its hosting controller while AppKit is
        // unwinding a close event. Reuse this non-releasing window on reopen.
        pendingShow = false
        if !draft.secret.isEmpty { draft.secret = "" }
        draft.didClose.send()
    }
}
