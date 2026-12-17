import AppKit
import SwiftUI
import HarveyCore

@MainActor
final class TextService: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private(set) lazy var mainPanel = PanelWindow { [weak self] in self?.open() }
    private var window: NSWindow?
    private var run: SelectionRun?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.servicesProvider = self
        DesktopApplication.installMenus(panel: mainPanel)
        mainPanel.install()
        mainPanel.requestShow(nil)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        mainPanel.requestShow(sender)
        return false
    }

    @objc(processSelection:userData:error:)
    func processSelection(_ pasteboard: NSPasteboard, userData: String?,
                          error: AutoreleasingUnsafeMutablePointer<NSString?>) {
        guard let value = userData, let operation = TextOperation(rawValue: value),
              let text = pasteboard.string(forType: .string),
              (try? Selection(text: text, operation: operation, language: .chinese)) != nil else {
            error.pointee = ui("Select 1–65,536 bytes of plain text.", "请选中 1 至 65,536 字节的纯文本。") as NSString
            return
        }
        // Return to the caller immediately. No network activity until the user confirms.
        open(text: text, operation: operation)
    }

    func open(text: String = "", operation: TextOperation = .translate) {
        window?.close()
        let run = SelectionRun()
        let content = SelectionEditor(run: run, text: text, operation: operation)
        let window = NSWindow(contentViewController: NSHostingController(rootView: content))
        window.title = ui("Harvey Mac AI · Text Tools", "Harvey Mac AI · 文本工具")
        window.isRestorable = false
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.center()
        self.window = window
        self.run = run
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        guard let closing = notification.object as? NSWindow, closing === window else { return }
        run?.reset()
        run = nil
        // Keep the closing preview alive until AppKit has finished this event.
        DispatchQueue.main.async { [weak self, closing] in
            if self?.window === closing { self?.window = nil }
        }
    }
}

@MainActor
final class SelectionRun: ObservableObject {
    @Published private(set) var result = ""
    @Published private(set) var status = ""
    @Published private(set) var busy = false
    private var task: Task<Void, Never>?
    private var active: UUID?

    func reset(cancelled: Bool = false) {
        active = nil
        task?.cancel()
        task = nil
        busy = false
        result = ""
        status = cancelled ? ui("Cancelled.", "已取消。") : ""
    }

    func submit(_ text: String, operation: TextOperation, language: OutputLanguage,
                model: Model, confirmRemote: Bool = false) {
        guard !busy else { return }
        reset()
        do {
            let selection = try Selection(text: text, operation: operation, language: language)
            guard (model.backend == .remote) == confirmRemote else { throw HarveyError.badEndpoint }
            let key = confirmRemote ? try Keychain.read(for: model.base) : nil
            let token = UUID()
            active = token
            busy = true
            task = Task { [weak self] in
                defer {
                    if self?.active == token {
                        self?.busy = false
                        self?.active = nil
                        self?.task = nil
                    }
                }
                do {
                    let answer: String
                    if let key {
                        answer = try await Chat.processRemotely(selection, with: model, key: key)
                    } else {
                        answer = try await Chat.process(selection, with: model)
                    }
                    try Task.checkCancellation()
                    if self?.active == token { self?.result = answer }
                } catch {
                    if self?.active == token { self?.status = explain(error) }
                }
            }
        } catch { status = explain(error) }
    }

    func copy() {
        guard !result.isEmpty else { return }
        let board = NSPasteboard.general
        board.clearContents()
        status = board.setString(result, forType: .string)
            ? ui("Copied.", "已复制。") : ui("Copy failed.", "复制失败。")
    }
}
