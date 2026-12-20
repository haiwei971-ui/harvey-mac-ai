// Independent native setup. The only optional system write is a reversible,
// explicitly reviewed provider choice. macOS owns consent and activation.
import AppKit
import SwiftUI

#if SESSION_TRIAL
@main
struct SessionTrial: App {
    var body: some Scene {
        Window("Harvey Siri Lab", id: "session") { TrialView() }
            .windowResizability(.contentSize)
    }
}
#endif

struct TrialView: View {
    @Environment(\.scenePhase) private var phase
    @State private var snapshot: Snapshot?
    @State private var check = Acceptance()
    @State private var opening = false
    @State private var message = ""
    @State private var details = false
    @State private var review: ChoiceReview?
    @State private var applying = false
    @State private var generation = 0

    private var busy: Bool { opening || applying }
    private var conflictingResult: Bool {
        guard let snapshot else { return false }
        return check.observed == .enabled && (snapshot.partner.chatGPT == .blocked ||
            snapshot.partner.access.denied)
    }
    private var passed: Bool { check.confirmed && !conflictingResult }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                Image(systemName: "waveform.circle.fill").font(.system(size: 38)).foregroundStyle(.tint)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Siri 与 ChatGPT").font(.title2.bold())
                    Text("Harvey Session · Beta 3 (\(Edition.build))").foregroundStyle(.secondary)
                }
                Spacer()
                if applying { ProgressView().controlSize(.small) }
                Button("退出") { NSApp.terminate(nil) }.disabled(applying)
            }.padding(20)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if let snapshot {
                        setup(snapshot)
                        if check.observed == .enabled || check.observed == .qwen { writing }
                        choiceControls(snapshot)
                        if !message.isEmpty {
                            Text(message).foregroundStyle(.secondary).textSelection(.enabled)
                                .accessibilityIdentifier("handoff-message")
                        }
                        DisclosureGroup("查看本机记录", isExpanded: $details) {
                            VStack(alignment: .leading, spacing: 6) {
                                Text("macOS \(snapshot.versionText) · \(snapshot.region.rawValue)")
                                Text(snapshot.partner.summary)
                                Text(snapshot.providerHint)
                                Text("仅供核对。系统界面和实际返回决定验收结果。")
                            }.font(.callout).foregroundStyle(.secondary).padding(.top, 5)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    } else {
                        ProgressView("正在读取本机扩展设置…")
                    }
                }.frame(maxWidth: .infinity, alignment: .leading).padding(20)
                    .disabled(busy)
            }
            Divider()
            HStack {
                Image(systemName: passed ? "checkmark.circle.fill" : "info.circle")
                    .foregroundStyle(passed ? Color.green : Color.secondary)
                Text(conflictingResult ? "扩展记录与界面冲突，请重新核对" : check.verdict.rawValue).font(.callout)
                    .accessibilityIdentifier(passed ? "trial-confirmed" : "trial-incomplete")
                Spacer()
                Button("重置记录") { check = Acceptance(); message = "" }
                    .disabled(busy).help("仅清空本窗口的手动记录，不改系统设置。")
            }.padding(16)
        }
        .frame(width: 570, height: 606)
        .sheet(item: $review) { request in
            ChoiceSheet(request: request, cancel: { review = nil }) {
                commit(request)
            }.id(request.id)
        }
        .task(id: phase) {
            guard !applying, phase == .active || snapshot == nil else { return }
            let epoch = generation
            let current = await Task.detached { Hardware.updatingProvider(Snapshot()) }.value
            guard !Task.isCancelled, epoch == generation, !applying else { return }
            if let previous = snapshot, current != previous {
                review = nil
                check = Acceptance()
                message = "扩展相关记录已变化，请按当前界面重新选择。"
            }
            snapshot = current
        }
        .onDisappear {
            review = nil
            check = Acceptance()
            message = ""
        }
    }

    @ViewBuilder private func setup(_ state: Snapshot) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("系统扩展", systemImage: "gearshape").font(.headline)
            if state.canReviewSettings {
                HStack {
                    Button("打开 Siri 设置") { navigate(.siri) }
                        .buttonStyle(.borderedProminent).accessibilityIdentifier("siri-home")
                    if state.canOpenSetup(check.observed) {
                        Button("打开 ChatGPT 设置") { navigate(.setup) }
                            .accessibilityIdentifier("direct-setup")
                    }
                }.disabled(busy)
                if state.partner.chatGPT == .blocked && check.observed == .unchecked {
                    Text("系统记录将 ChatGPT 标为不可用。若设置中只有 Qwen，请保持关闭。若出现千问授权，请点 Not Now。")
                        .accessibilityIdentifier("blocked-setup")
                } else if check.observed == .unchecked {
                    Text("在 Siri 设置的 Extension 或 Set Up Extensions 中查看提供方。请勿开启 Qwen。")
                }
            } else {
                Text(state.setupHold)
                if state.eligibility.language.needsReview {
                    Button("打开语言与地区") { navigate(.language) }
                } else if state.partner.access.denied {
                    Button("查看屏幕时间限制") { navigate(.restrictions) }
                }
            }
            Picker("系统实际显示", selection: $check.observed) {
                ForEach(Observation.allCases, id: \.self) { item in Text(item.rawValue).tag(item) }
            }.accessibilityIdentifier("trial-siri").frame(maxWidth: 350).disabled(busy)
            if check.observed == .available && state.canReviewSettings {
                Text("仅在系统明确显示 ChatGPT 时选 Set Up 或 Use Extension。若显示 Qwen，请选 Not Now。")
                    .font(.callout).foregroundStyle(.secondary)
            }
            if state.canReviewSettings && (check.observed.missingChatGPT || check.observed == .pending) {
                VStack(alignment: .leading, spacing: 9) {
                    Text(check.observed == .qwen && state.partner.chatGPT == .notBlocked ?
                         "若出现千问授权，请点 Not Now。核对备忘录中创作框的名称。" :
                         state.setupGuidance(check.observed)).fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("trial-guidance")
                    if state.eligibility.policyInputs.contains(.account) {
                        Button("查看 Apple 账户设置") { navigate(.account) }
                        Text("仅核对自己的真实账户资料。无需退出 iCloud 或更改账单地区。")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    if state.partner.chatGPT == .blocked {
                        Link("联系 Apple 支持", destination: URL(string: "https://support.apple.com/contact")!)
                    }
                }.padding(12).frame(maxWidth: .infinity, alignment: .leading)
                    .background(.quaternary, in: RoundedRectangle(cornerRadius: 10))
            }
            if check.observed == .enabled && !conflictingResult {
                Toggle("Siri 已标明 ChatGPT 并回答了测试问题", isOn: $check.siri)
                    .accessibilityIdentifier("trial-siri-result")
                Text("用英语测试时说 “Ask ChatGPT what twelve plus seven is.” 请核对来源和答案 19。")
                    .font(.callout).foregroundStyle(.secondary)
            }
        }
    }

    private var writing: some View {
        VStack(alignment: .leading, spacing: 9) {
            Divider()
            HStack {
                Label("备忘录 · 系统创作", systemImage: "square.and.pencil").font(.headline)
                Spacer()
                Button("打开备忘录") {
                    message = NativeSettings.openNotes() ? "" : "请手动打开备忘录。"
                }.accessibilityIdentifier("trial-notes")
            }
            Text("新建空白备忘录，打开 Writing Tools → Compose，核对创作框的提供方。")
            Picker("创作框显示", selection: $check.composer) {
                ForEach(ComposeProvider.allCases, id: \.self) { item in Text(item.rawValue).tag(item) }
            }.accessibilityIdentifier("trial-compose").frame(maxWidth: 350)
            if check.canVerifyWriting && !conflictingResult {
                Text("输入「写一封明天下午三点开会的邀请函」，核对时间和结果来源。")
                Toggle("系统创作框已用 ChatGPT 返回邀请函", isOn: $check.writing)
                    .accessibilityIdentifier("trial-compose-result")
            } else if check.composer == .qwen && check.observed == .qwen {
                Text("两处仍显示千问。无需向千问发送文本。若 ChatGPT 被标记为不可用，请保持当前设置。")
            } else if check.composer == .qwen {
                Text("请关闭旧创作框，保存工作后退出并重新打开备忘录。若新创作框仍标明千问，保留未通过状态，无需发送文字。")
            } else if check.composer != .unchecked {
                Text(check.composer.hint)
            }
        }
    }

    @ViewBuilder private func choiceControls(_ state: Snapshot) -> some View {
        #if NATIVE_SELECTION || HARVEY_UI_FIXTURE
        if let choice = NativeChoice.offer(state, check) {
            Divider()
            VStack(alignment: .leading, spacing: 8) {
                Text(choice == .preferChatGPT ?
                     "两项服务均未被标记为不可用，当前偏好仍是千问。可先备份再切换偏好，是否提供扩展由 macOS 决定。" :
                     state.partner.recoveryHelp)
                    .fixedSize(horizontal: false, vertical: true)
                Button(choice.action.rawValue) { review = ChoiceReview(state, check) }
                    .accessibilityIdentifier("trial-choice")
            }
        } else if state.partner.backup != .none {
            Text(state.partner.recoveryHelp).foregroundStyle(.secondary)
        }
        #endif
    }

    @MainActor private func commit(_ request: ChoiceReview) {
        guard !busy, review?.id == request.id else { return }
        review = nil
        guard snapshot == request.snapshot, check == request.evidence, request.deadline > .now else {
            message = "确认过期或系统状态已变化。没有执行。"
            return
        }
        #if NATIVE_SELECTION || HARVEY_UI_FIXTURE
        applying = true
        generation += 1
        message = ""
        let evidence = check
        check = Acceptance()
        Task {
            let (result, current) = await Task.detached(priority: .userInitiated) {
                let read = { Hardware.updatingProvider(Snapshot()) }
                #if HARVEY_UI_FIXTURE
                let store = Hardware.choiceStore
                let running = { false }
                #else
                let store = PartnerPreferences()
                let running = {
                    !NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.systempreferences").isEmpty
                }
                #endif
                let response = request.apply(confirmed: true, currentEvidence: evidence,
                                             store: store, read: read, settingsRunning: running)
                let fresh = read()
                return (response.verified(after: request.choice.action, snapshot: fresh), fresh)
            }.value
            snapshot = current
            message = result.text
            applying = false
        }
        #endif
    }

    @MainActor private func navigate(_ pane: NativeSettings) {
        guard !busy, review == nil else { return }
        opening = true
        message = ""
        Task {
            let sent = await pane.open(observed: check.observed)
            if sent || pane == .setup { check = Acceptance() }
            if !sent { message = "未打开目标面板。请在系统设置 → " + pane.path + " 核对可用选项。" }
            opening = false
        }
    }
}

private struct ChoiceSheet: View {
    let request: ChoiceReview
    let cancel: () -> Void
    let apply: () -> Void
    @State private var accepted = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(request.choice.action.rawValue).font(.title2.bold())
            Text(request.choice.action.impact).fixedSize(horizontal: false, vertical: true)
            Text("仅本次有效，2 分钟后过期。不会修改系统资格或自动发送内容。")
                .foregroundStyle(.secondary)
            Toggle("我已核对影响，同意本次操作", isOn: $accepted)
                .accessibilityIdentifier("trial-consent")
            HStack {
                Spacer()
                Button("取消", action: cancel).keyboardShortcut(.cancelAction)
                    .accessibilityIdentifier("trial-cancel")
                Button("确认本次操作") { if accepted { apply() } }
                    .disabled(!accepted).accessibilityIdentifier("trial-confirm")
            }
        }.padding(24).frame(width: 440)
        .task(id: request.id) {
            do { try await Task.sleep(until: request.deadline, clock: .continuous) } catch { return }
            if !Task.isCancelled { cancel() }
        }
    }
}
