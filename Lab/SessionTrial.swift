// Standalone, unprivileged on-device trial. Its build omits the vendor engine,
// credentials, provider writer, helpers, privileged operations and all fixtures.
import AppKit
import SwiftUI

@main
struct SessionTrial: App {
    var body: some Scene {
        Window("Harvey Siri Lab · 会话试验", id: "session") { TrialView() }
            .windowResizability(.contentSize)
    }
}

private struct TrialView: View {
    @State private var original: Snapshot?
    @State private var expiry: ContinuousClock.Instant?
    @State private var siri = false
    @State private var compose = false
    @State private var consent = false
    @State private var busy = false
    @State private var result: Notice?
    @State private var openFailed = false

    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            Label("重新载入系统智能服务", systemImage: "waveform.circle.fill").font(.title2.bold())
            Text("Harvey Siri Lab · Beta 3 (\(Edition.build)) · 国行 Mac 会话试验")
                .font(.callout).foregroundStyle(.secondary)
            Divider()
            if let result {
                Text(result.text).textSelection(.enabled)
                Text("仅当 Siri 扩展和备忘录的 Compose 都显示 ChatGPT 并返回标明来源的结果，才算通过。")
                HStack {
                    Button("打开 Siri 设置") {
                        openFailed = !NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Siri-Settings.extension")!)
                    }
                    Button("打开备忘录") {
                        openFailed = !NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Notes.app", isDirectory: true))
                    }
                    Spacer()
                    Button("退出") { NSApp.terminate(nil) }
                }
                if openFailed { Text("未能自动打开，请手动打开对应应用。") }
            } else if busy {
                ProgressView("正在请求刷新并等待系统更新。不会自动重试。")
            } else if let original, let expiry {
                Text(SessionReason.blockedSelection.detail)
                Toggle("Siri 的扩展列表中只有 Qwen", isOn: $siri)
                Toggle("备忘录中显示 Compose with Qwen", isOn: $compose)
                Text(Change.reloadSession.impact).foregroundStyle(.secondary)
                Toggle("已保存工作，同意仅刷新本次", isOn: $consent)
                HStack {
                    Button("取消") { NSApp.terminate(nil) }.keyboardShortcut(.cancelAction)
                    Spacer()
                    Button("刷新当前用户的智能服务") { start(original, deadline: expiry) }
                        .buttonStyle(.borderedProminent).disabled(!(siri && compose && consent))
                }
            } else {
                ProgressView("正在读取本机当前设置…")
            }
        }
        .fixedSize(horizontal: false, vertical: true).frame(width: 460, alignment: .leading).padding(24)
        .task {
            guard original == nil, result == nil, !busy else { return }
            let baseline = await Task.detached { Hardware.read() }.value
            guard baseline.reloadReason(.qwen, .qwen) == .blockedSelection else {
                result = Notice(.warning, "本机不符合这次已选 ChatGPT 却仍显示千问的试验条件，未执行刷新。当前记录为 \(baseline.partner.summary)。")
                return
            }
            original = baseline
            expiry = .now.advanced(by: .seconds(120))
        }
    }

    @MainActor private func start(_ baseline: Snapshot, deadline: ContinuousClock.Instant) {
        guard siri, compose, consent, !busy, result == nil else { return }
        busy = true
        consent = false
        Task {
            result = await Task.detached {
                let current = Hardware.read()
                guard current == baseline, ContinuousClock.now < deadline,
                      current.reloadReason(.qwen, .qwen) == .blockedSelection else {
                    return Notice(.warning, "状态变化或确认已过期。本次没有执行。")
                }
                let response = UserSession.request()
                guard response.kind == .info else { return response }
                let updated = UserSession.settled(from: current, read: { Hardware.updatingProvider(current) })
                return response.afterReload(from: current, to: updated)
            }.value
            busy = false
        }
    }
}
