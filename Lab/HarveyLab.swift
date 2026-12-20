import AppKit
import SwiftUI

struct Proposal: Identifiable {
    let id = UUID()
    let change: Change
    let snapshot: Snapshot
    let observed: Observation
    let composer: ComposeProvider
    var expires: ContinuousClock.Instant = .now.advanced(by: .seconds(120))
}

@MainActor
final class LabModel: ObservableObject {
    let editor = NativeEditor()
    @Published var state: Snapshot?
    @Published private(set) var writingSupport = WritingSupport.unknown
    @Published var evidence = Acceptance()
    @Published var proposal: Proposal?
    @Published private(set) var scanning = false
    @Published private(set) var working: Change?
    @Published private(set) var reloadRequested = false
    @Published var notice: Notice?
    @Published var closeRequested = false
    enum CopiedItem { case report, sample }
    @Published var copied: CopiedItem?
    var busy: Bool { scanning || working != nil }
    private var partnerRefresh: Task<Void, Never>?

    // System Settings can change the provider while this window is in the background.
    // Keep observations on ordinary app switches. Never run a system action on return.
    func refreshPartner() {
        partnerRefresh?.cancel()
        guard !busy, let baseline = state, baseline.supported else { return }
        partnerRefresh = Task { [weak self] in
            let current = await Task.detached(priority: .utility) { Hardware.updatingProvider(baseline) }.value
            guard !Task.isCancelled else { return }
            self?.reconcileProvider(current, after: baseline)
        }
    }

    func reconcileProvider(_ current: Snapshot, after baseline: Snapshot) {
        guard !busy, state == baseline, baseline != current else { return }
        proposal = nil
        evidence = Acceptance()
        copied = nil
        state = current
        if notice == nil || notice?.kind == .info {
            if baseline.partner.chatGPT == .blocked && current.partner.chatGPT == .notBlocked {
                notice = Notice(.info, "ChatGPT 不可用标记已消失。请重新打开 Siri 设置，确认是否出现 ChatGPT，再检查备忘录的创作入口。")
            } else {
                notice = Notice(.warning, "系统扩展或可用性记录已变化，之前的核对结果已清空。请以当前 Siri 设置和创作面板为准。")
            }
        }
    }

    func scan() {
        guard !busy && proposal == nil else { return }
        partnerRefresh?.cancel()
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
        guard let state, !busy, proposal == nil, action != .reloadSession || !reloadRequested,
              state.allows(action, observed: evidence.observed, composer: evidence.composer) else { return }
        proposal = Proposal(change: action, snapshot: state, observed: evidence.observed, composer: evidence.composer)
    }

    func expire(_ item: Proposal) {
        guard proposal?.id == item.id else { return }
        proposal = nil
        notice = Notice(.warning, "确认已过期，没有执行操作。请重新检测。")
    }

    func confirm(_ decision: Proposal, consented: Bool) {
        guard consented, !busy, let active = proposal, active.id == decision.id else { return }
        guard active.expires > .now, active.snapshot == state, active.observed == evidence.observed,
              active.composer == evidence.composer,
              active.snapshot.allows(active.change, observed: active.observed, composer: active.composer) else {
            expire(active)
            return
        }
        if active.change == .reloadSession { reloadRequested = true }
        partnerRefresh?.cancel()
        proposal = nil
        working = active.change
        copied = nil
        notice = nil
        evidence = Acceptance()
        Task {
            let response = await Task.detached(priority: .userInitiated) {
                Components.run(active.change, checked: active.snapshot, observed: active.observed, composer: active.composer)
            }.value
            let updated = await Task.detached {
                let first = Hardware.read()
                guard active.change == .reloadSession && response.kind == .info else { return first }
                return UserSession.settled(from: active.snapshot, read: { Hardware.updatingProvider(first) })
            }.value
            writingSupport = Hardware.writingSupport()
            state = updated
            notice = active.change == .reloadSession
                ? response.afterReload(from: active.snapshot, to: updated)
                : response.verified(after: active.change, snapshot: updated)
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
        let view = LabView(model: model, quitAnyway: { [weak self] in
            guard let self, model.working != nil && model.closeRequested else { return }
            allowExit = true
            NSApp.terminate(nil)
        })
        let win = NSWindow(contentViewController: NSHostingController(rootView: view))
        #if HARVEY_UI_FIXTURE
        if CommandLine.arguments.contains("--setup-view") {
            win.contentViewController = NSHostingController(rootView: TrialView())
        }
        #endif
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
        windows.addItem(withTitle: "最小化", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        windows.addItem(withTitle: "关闭窗口", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        NSApp.mainMenu = bar
        NSApp.windowsMenu = windows
        show()
        model.scan()
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        if window?.isVisible == true { model.refreshPartner() }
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
