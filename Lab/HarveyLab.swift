import AppKit
import SwiftUI

struct Proposal: Identifiable {
    let id = UUID()
    let change: Change
    let snapshot: Snapshot
    let observed: Observation
}

@MainActor
final class LabModel: ObservableObject {
    @Published var state: Snapshot?
    @Published var evidence = Acceptance()
    @Published var proposal: Proposal?
    @Published var busy = false
    @Published var message = ""

    func scan() {
        guard !busy && proposal == nil else { return }
        busy = true
        Task {
            let latest = await Task.detached(priority: .userInitiated) { Hardware.read() }.value
            state = latest
            evidence = Acceptance()
            busy = false
        }
    }

    func propose(_ action: Change) {
        guard let state, !busy, proposal == nil,
              state.allows(action, observed: evidence.observed) else { return }
        proposal = Proposal(change: action, snapshot: state, observed: evidence.observed)
    }

    func confirm(_ decision: Proposal, consented: Bool) {
        guard consented, !busy, proposal?.id == decision.id, decision.snapshot == state,
              decision.observed == evidence.observed,
              decision.snapshot.allows(decision.change, observed: decision.observed) else { return }
        proposal = nil
        busy = true
        message = "请核对 macOS 授权提示。正在处理「\(decision.change.rawValue)」…"
        evidence = Acceptance()
        Task {
            let response = await Task.detached(priority: .userInitiated) {
                Components.run(decision.change, checked: decision.snapshot, observed: decision.observed)
            }.value
            state = await Task.detached { Hardware.read() }.value
            message = response
            busy = false
        }
    }
}

struct ConsentView: View {
    @ObservedObject var model: LabModel
    let item: Proposal
    @State private var consent = false
    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            Label(item.change.rawValue, systemImage: "exclamationmark.triangle.fill").font(.title2.bold())
            Text(item.change.impact).fixedSize(horizontal: false, vertical: true)
            Text("系统组件来自 MacOverseas 与 enableMacosAI。授权只针对本次操作。请仅在 macOS 授权窗口输入密码。")
                .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Toggle("我了解风险，已做好备份，确认仅执行此项", isOn: $consent)
            HStack {
                Spacer()
                Button("取消") { model.proposal = nil }.keyboardShortcut(.cancelAction)
                Button("继续并请求系统授权", role: .destructive) {
                    model.confirm(item, consented: consent)
                }.disabled(!consent)
            }
        }.padding(24).frame(width: 420)
    }
}

struct LabView: View {
    @ObservedObject var model: LabModel
    private func openSettings(_ privacy: Bool = false) {
        let id = privacy ? "com.apple.settings.PrivacySecurity.extension" : "com.apple.Siri-Settings.extension"
        guard let url = URL(string: "x-apple.systempreferences:" + id), NSWorkspace.shared.open(url) else {
            model.message = "未能跳转，请手动打开系统设置 → " + (privacy ? "隐私与安全性" : "Siri")
            return
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                Image(systemName: "waveform.circle.fill").font(.system(size: 38)).foregroundStyle(.indigo)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Siri 与 ChatGPT").font(.title2.bold())
                    Text("Harvey Siri Lab  ·  国行 Mac 实验版  ·  无需 API 密钥").foregroundStyle(.secondary)
                }
                Spacer()
                if model.busy { ProgressView().controlSize(.small) }
                Button("重新检测") { model.scan() }.disabled(model.busy)
            }.padding(20)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if !model.message.isEmpty {
                        Text(model.message).textSelection(.enabled).padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
                    }
                    if let state = model.state {
                        settings(state)
                        if !model.evidence.confirmed {
                            Text(state.next(model.evidence)).font(.callout.weight(.medium))
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        if model.evidence.observed == .enabled {
                            verify
                        } else if [.absent, .qwen].contains(model.evidence.observed) || state.owned {
                            experiments(state)
                        }
                        if state.owned || state.locationStore { recovery(state) }
                        HStack {
                            Link("Apple 使用说明", destination: URL(string: "https://support.apple.com/zh-hans/guide/mac-help/mchlfc5cf131/27/mac/27")!)
                            Spacer()
                            Button("复制脱敏状态") {
                                NSPasteboard.general.clearContents()
                                NSPasteboard.general.setString(state.report(model.evidence), forType: .string)
                            }
                        }.font(.caption)
                    } else { Text("正在读取本机状态…") }
                }.padding(20).disabled(model.busy)
            }
        }
        .frame(minWidth: 530, idealWidth: 590, minHeight: 480, idealHeight: 680)
        .sheet(item: $model.proposal) { item in ConsentView(model: model, item: item) }
    }

    private func settings(_ state: Snapshot) -> some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 11) {
                HStack {
                    Text("macOS \(state.versionText)").monospacedDigit()
                    Spacer()
                    Text(state.region.rawValue)
                    Text("·")
                    Text(state.protection.rawValue)
                }
                Text(state.readiness.rawValue + " · " + (state.installed ? "检测到区码扩展文件" : "未检出区码扩展文件"))
                    .foregroundStyle(.secondary)
                Divider()
                HStack {
                    Text("系统设置 → Siri → 扩展").font(.headline)
                    Spacer()
                    Button("打开 Siri 设置") { openSettings() }.buttonStyle(.borderedProminent)
                }
                Text("请按设置页实际显示选择。设备端模型就绪时也可能只有千问。")
                    .font(.callout).foregroundStyle(.secondary)
                Picker("我看到了", selection: $model.evidence.observed) {
                    ForEach(Observation.allCases, id: \.self) { status in Text(status.rawValue).tag(status) }
                }
            }.padding(9)
        }
    }

    private func experiments(_ state: Snapshot) -> some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 10) {
                Label("系统实验", systemImage: "exclamationmark.triangle").foregroundStyle(.orange).font(.headline)
                Text("第三方内核扩展需要降低启动安全性，可能影响启动、系统更新和 iPhone / iPad 应用。先备份，不确定时请停止。")
                    .fixedSize(horizontal: false, vertical: true)
                HStack {
                    Link("风险与恢复说明", destination: URL(string: "https://github.com/haiwei971-ui/harvey-mac-ai/blob/experimental/siri-lab/Lab/README.md")!)
                    Spacer()
                    Button("隐私与安全性") { openSettings(true) }
                }
                Divider()
                HStack {
                    if !state.owned { option(.install, state) }
                    else {
                        option(.refresh, state)
                        option(.locate, state)
                    }
                }
                Text("每项都单独确认。安装包含开机加载项。定位实验影响整台 Mac，不更改网络或 Apple 账户。")
                    .font(.caption).foregroundStyle(.secondary)
            }.frame(maxWidth: .infinity, alignment: .leading).padding(9)
        }
    }

    private var verify: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 11) {
                Label(model.evidence.confirmed ? "两项均已手动确认" : "在系统中验收（手动）",
                      systemImage: model.evidence.confirmed ? "checkmark.circle.fill" : "checklist").font(.headline)
                Text("唤起 Siri，说「问 ChatGPT，十二加七是多少？」核对答案 19 和 ChatGPT 来源。")
                Toggle("Siri 显示来自 ChatGPT 的正确回答", isOn: $model.evidence.siri)
                Divider()
                Text("在备忘录写「明天下午三点开会」，选取这句话，使用系统写作工具中的 ChatGPT 撰写邀请函，核对时间。")
                Toggle("写作工具已用 ChatGPT 生成邀请函", isOn: $model.evidence.writing)
                Text("仅本次窗口记录。不会读取 Siri 对话、备忘录或屏幕。").font(.caption).foregroundStyle(.secondary)
            }.frame(maxWidth: .infinity, alignment: .leading).padding(9)
        }
    }

    private func recovery(_ state: Snapshot) -> some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 9) {
                Label("还原", systemImage: "arrow.uturn.backward.circle").font(.headline)
                Text("若使用过定位，先恢复并核对结果。然后卸载、重启，最后在恢复模式还原安全策略。删除应用不会还原系统。")
                HStack {
                    if state.locationStore { option(.restore, state) }
                    if state.owned { option(.remove, state) }
                }
            }.frame(maxWidth: .infinity, alignment: .leading).padding(9)
        }
    }

    private func option(_ change: Change, _ state: Snapshot) -> some View {
        Button(change.rawValue + "…") { model.propose(change) }
            .disabled(!state.allows(change, observed: model.evidence.observed))
    }
}

@MainActor
final class LabDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    let model = LabModel()
    var window: NSWindow?
    func applicationDidFinishLaunching(_ notification: Notification) {
        let win = NSWindow(contentViewController: NSHostingController(rootView: LabView(model: model)))
        win.title = "Harvey Siri Lab"
        win.styleMask = [.titled, .closable, .miniaturizable, .resizable]
        win.isReleasedWhenClosed = false
        win.isRestorable = false
        win.delegate = self
        win.center()
        window = win
        let bar = NSMenu()
        let appMenu = NSMenu()
        bar.addItem(withTitle: "Harvey Siri Lab", action: nil, keyEquivalent: "").submenu = appMenu
        appMenu.addItem(withTitle: "关闭窗口", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        appMenu.addItem(withTitle: "退出 Harvey Siri Lab", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        NSApp.mainMenu = bar
        NSApp.activate()
        win.makeKeyAndOrderFront(nil)
        model.scan()
    }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        window?.deminiaturize(nil)
        window?.makeKeyAndOrderFront(nil)
        return true
    }
    func windowWillClose(_ notification: Notification) {
        model.evidence = Acceptance()
        if !model.busy { NSApp.terminate(nil) }
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { !model.busy }
}

#if !LAB_TEST
@main @MainActor
enum HarveyLab {
    static let delegate = LabDelegate()
    static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.regular)
        app.delegate = delegate
        app.run()
    }
}
#endif
