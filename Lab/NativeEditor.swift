import AppKit

/// A standard AppKit text system, with the OS's own Writing Tools panel.
/// This window never substitutes an app reply for a system-generated result.
@MainActor
final class NativeEditor: NSObject, NSWindowDelegate {
    private var panel: NSWindow?
    private weak var textView: NSTextView?
    private weak var status: NSTextField?

    func open() {
        if let panel {
            if panel.isMiniaturized { panel.deminiaturize(nil) }
            panel.makeKeyAndOrderFront(nil)
            return
        }
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 560, height: 330),
                              styleMask: [.closable, .titled, .miniaturizable, .resizable],
                              backing: .buffered, defer: false)
        window.title = "macOS 写作工具"
        window.isReleasedWhenClosed = false
        window.isRestorable = false
        window.minSize = NSSize(width: 460, height: 275)
        window.delegate = self
        let editor = NSTextView.scrollableTextView()
        guard let text = editor.documentView as? NSTextView else { return }
        text.isRichText = false
        text.isAutomaticSpellingCorrectionEnabled = false
        text.writingToolsBehavior = .complete
        text.font = .systemFont(ofSize: 15)
        text.textContainerInset = NSSize(width: 8, height: 10)
        text.string = Proofread.sample
        text.setAccessibilityIdentifier("native-sample")
        let instructions = NSTextField(wrappingLabelWithString: "这是系统面板。选「创作」（Compose…）查看提供方。仅打开面板不代表接入成功。关闭此窗口会清空文本。")
        instructions.textColor = .secondaryLabelColor
        let launch = NSButton(title: "显示系统写作工具", target: self, action: #selector(showTools))
        launch.setAccessibilityIdentifier("native-panel")
        let reset = NSButton(title: "选中全部", target: self, action: #selector(selectText))
        let controls = NSStackView(views: [reset, launch])
        controls.orientation = .horizontal
        guard let content = window.contentView else { return }
        for view in [instructions, editor, controls] {
            view.translatesAutoresizingMaskIntoConstraints = false
            content.addSubview(view)
        }
        NSLayoutConstraint.activate([
            instructions.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 20),
            instructions.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -20),
            instructions.topAnchor.constraint(equalTo: content.topAnchor, constant: 18),
            editor.leadingAnchor.constraint(equalTo: instructions.leadingAnchor),
            editor.trailingAnchor.constraint(equalTo: instructions.trailingAnchor),
            editor.topAnchor.constraint(equalTo: instructions.bottomAnchor, constant: 14),
            editor.bottomAnchor.constraint(equalTo: controls.topAnchor, constant: -14),
            controls.trailingAnchor.constraint(equalTo: editor.trailingAnchor),
            controls.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -16)
        ])
        panel = window
        textView = text
        status = instructions
        window.center()
        window.makeKeyAndOrderFront(nil)
        selectText()
    }

    @objc private func selectText() {
        guard let textView else { return }
        panel?.makeFirstResponder(textView)
        textView.selectAll(nil)
    }

    @objc private func showTools() {
        guard let textView else { return }
        panel?.makeFirstResponder(textView)
        // Standard action documented for NSToolbarItem.Identifier.writingToolsItemIdentifier.
        if !NSApp.sendAction(NSSelectorFromString("showWritingTools:"), to: textView, from: nil) {
            status?.stringValue = "系统未响应。请右键选中文字，查看「写作工具 → 显示写作工具」。"
        }
    }

    func close() { panel?.close() }
    func windowWillClose(_ notification: Notification) {
        guard let window = notification.object as? NSWindow, window === panel else { return }
        textView?.undoManager?.removeAllActions()
        textView?.string = ""
        panel = nil
    }
}
