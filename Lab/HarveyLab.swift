import AppKit
import SwiftUI

struct Proposal: Identifiable {
    let id = UUID()
    let change: Change
    let snapshot: Snapshot
    let observed: Observation
    var expires: ContinuousClock.Instant = .now.advanced(by: .seconds(120))
}

@MainActor
final class LabModel: ObservableObject {
    let editor = NativeEditor()
    let workspace = GPTWorkspace()
    @Published var state: Snapshot?
    @Published private(set) var writingSupport = WritingSupport.unknown
    @Published var evidence = Acceptance()
    @Published var proposal: Proposal?
    @Published private(set) var scanning = false
    @Published private(set) var working: Change?
    @Published var notice: Notice?
    @Published var closeRequested = false
    enum CopiedItem { case report, sample }
    @Published var copied: CopiedItem?
    var busy: Bool { scanning || working != nil }

    func scan() {
        guard !busy && proposal == nil else { return }
        scanning = true
        copied = nil
        notice = nil
        evidence = Acceptance()
        Task {
            let fresh = await Task.detached(priority: .userInitiated) { Hardware.read() }.value
            writingSupport = Hardware.writingSupport()
            state = fresh
            scanning = false
        }
    }

    func propose(_ action: Change) {
        guard let state, !busy, proposal == nil, state.allows(action, observed: evidence.observed) else { return }
        proposal = Proposal(change: action, snapshot: state, observed: evidence.observed)
    }

    func expire(_ item: Proposal) {
        guard proposal?.id == item.id else { return }
        proposal = nil
        notice = Notice(.warning, "确认已过期，没有执行操作。请重新检测。")
    }

    func confirm(_ decision: Proposal, consented: Bool) {
        guard consented, !busy, let active = proposal, active.id == decision.id else { return }
        guard active.expires > .now, active.snapshot == state, active.observed == evidence.observed,
              active.snapshot.allows(active.change, observed: active.observed) else { expire(active); return }
        proposal = nil
        working = active.change
        copied = nil
        notice = nil
        evidence = Acceptance()
        Task {
            let response = await Task.detached(priority: .userInitiated) {
                Components.run(active.change, checked: active.snapshot, observed: active.observed)
            }.value
            let updated = await Task.detached { Hardware.read() }.value
            writingSupport = Hardware.writingSupport()
            state = updated
            notice = response.verified(after: active.change, snapshot: updated)
            working = nil
            closeRequested = false
        }
    }

    func copy(_ item: CopiedItem) {
        guard !busy, let state else { return }
        let text = item == .sample ? Proofread.sample : state.report(evidence, support: writingSupport)
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        copied = pasteboard.setString(text, forType: .string) ? item : nil
        if copied == nil { notice = Notice(.warning, "未能复制。请稍后再试。") }
    }
}

@MainActor
final class LabDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    let model = LabModel()
    private(set) var window: NSWindow?
    private var allowExit = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.servicesProvider = self
        let view = LabView(model: model, quitAnyway: { [weak self] in
            guard let self, model.working != nil && model.closeRequested else { return }
            allowExit = true
            NSApp.terminate(nil)
        })
        let win = NSWindow(contentViewController: NSHostingController(rootView: view))
        win.title = "Harvey Siri Lab"
        win.styleMask = [.titled, .closable, .miniaturizable, .resizable]
        win.isReleasedWhenClosed = false
        win.isRestorable = false
        win.tabbingMode = .disallowed
        win.hidesOnDeactivate = false
        win.setContentSize(NSSize(width: 610, height: 655))
        win.delegate = self
        win.center()
        window = win
        let bar = NSMenu()
        func menu(_ name: String) -> NSMenu {
            let sub = NSMenu(title: name)
            bar.addItem(withTitle: name, action: nil, keyEquivalent: "").submenu = sub
            return sub
        }
        let app = menu("Harvey Siri Lab")
        app.addItem(withTitle: "关于 Harvey Siri Lab", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        app.addItem(.separator())
        app.addItem(withTitle: "隐藏 Harvey Siri Lab", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        app.addItem(withTitle: "退出 Harvey Siri Lab", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let edit = menu("编辑")
        edit.addItem(withTitle: "剪切", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "拷贝", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "粘贴", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "全选", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        let windows = menu("窗口")
        windows.addItem(withTitle: "显示主窗口", action: #selector(show), keyEquivalent: "1").target = self
        windows.addItem(withTitle: "提问与写作", action: #selector(openWriting), keyEquivalent: "2").target = self
        windows.addItem(withTitle: "最小化", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        windows.addItem(withTitle: "关闭窗口", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        NSApp.mainMenu = bar
        NSApp.windowsMenu = windows
        show()
        model.scan()
    }

    @objc private func openWriting() {
        guard model.working == nil, model.proposal == nil else { return }
        model.workspace.open()
    }

    @objc(harveyWrite:userData:error:)
    func harveyWrite(_ board: NSPasteboard, userData: String?, error outError: AutoreleasingUnsafeMutablePointer<NSString?>) {
        guard model.working == nil, model.proposal == nil,
              let code = userData, let action = ["ask": GPTTask.ask, "draft": .draft, "polish": .polish, "summary": .summary][code],
              let value = board.string(forType: .string) else {
            outError.pointee = "请选择纯文本，等系统任务完成后重试。"
            return
        }
        do { try model.workspace.accept(value, action: action) }
        catch GPTProblem.busy {
            model.workspace.open()
            outError.pointee = "已有草稿或任务。请先保留结果并点「清空」，再处理新的选区。"
        } catch {
            outError.pointee = "没有导入。请缩短选区或检查文本格式。"
        }
    }

    @objc func show() {
        guard let window else { return }
        if NSApp.isHidden { NSApp.unhide(nil) }
        if window.isMiniaturized { window.deminiaturize(nil) }
        if !NSApp.isActive { NSApp.activate() }
        window.makeKeyAndOrderFront(nil)
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        show()
        return true
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        if model.proposal != nil { model.proposal = nil; return false }
        guard model.working == nil else { model.closeRequested = true; return false }
        return true
    }

    func windowWillClose(_ notification: Notification) {
        model.editor.close()
        model.proposal = nil
        model.evidence = Acceptance()
        model.copied = nil
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard !allowExit, model.working != nil else { return .terminateNow }
        model.closeRequested = true
        show()
        return .terminateCancel
    }
}

#if !LAB_TEST
@main @MainActor
enum HarveyLab {
    static let delegate = LabDelegate()
    static func main() {
        if Array(CommandLine.arguments.dropFirst()) == ["--check"] {
            let state = Hardware.read()
            print(state.report(Acceptance(), support: Hardware.writingSupport()))
            print("检查范围 · 只读环境与安装包完整性，未验证 ChatGPT")
            exit(state.supported && state.locationAssetsOK && state.regionAssetsOK ? 0 : 2)
        }
        let app = NSApplication.shared
        app.setActivationPolicy(.regular)
        app.delegate = delegate
        app.run()
    }
}
#endif
