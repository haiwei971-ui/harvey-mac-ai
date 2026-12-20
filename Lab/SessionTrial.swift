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
    @State private var restart = RestartReview(defaults: .standard)
    @State private var boot: UUID?
    @State private var scanID = UUID()
    @State private var checking = true
    @State private var stable = false

    private var busy: Bool { opening || applying || checking }
    private var conflictingResult: Bool { snapshot?.resultConflict(check) ?? false }
    private var passed: Bool { stable && check.confirmed && !conflictingResult }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                Image(systemName: "waveform.circle.fill").font(.system(size: 38)).foregroundStyle(.tint)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Siri 与 ChatGPT").font(.title2.bold())
                    Text("Harvey Session · Beta 3 (\(Edition.build))").foregroundStyle(.secondary)
                }
                Spacer()
                if applying || checking { ProgressView().controlSize(.small) }
                Button("重新读取") { rescan() }
                    .disabled(busy || review != nil).keyboardShortcut("r")
                    .accessibilityIdentifier("reread-provider")
                Button("退出") { NSApp.terminate(nil) }.disabled(applying)
            }.padding(20)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if let snapshot {
                        restartPanel(snapshot)
                        if !message.isEmpty {
                            Text(message).foregroundStyle(.secondary).textSelection(.enabled)
                                .accessibilityIdentifier("handoff-message")
                        }
                        if stable {
                            setup(snapshot)
                            if check.observed != .unchecked { writing(snapshot) }
                            choiceControls(snapshot)
                        }
                        DisclosureGroup("查看本机记录", isExpanded: $details) {
                            VStack(alignment: .leading, spacing: 6) {
                                Text("macOS \(snapshot.versionText) · \(snapshot.region.rawValue)")
                                Text("本次 · " + snapshot.partner.summary)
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
                Text(stable ? (snapshot?.nativeStatus(check) ?? "待核对") :
                        (checking ? "正在核对系统记录…" : "尚未读取到稳定记录")).font(.callout)
                    .accessibilityIdentifier(passed ? "trial-confirmed" : "trial-incomplete")
                Spacer()
                Button("复制脱敏状态") { copyReport() }
                    .disabled(busy || !stable).accessibilityIdentifier("copy-handoff")
                Button("重置核对") { check = Acceptance(); message = "" }
                    .disabled(busy).help("仅清空本窗口的手动记录，保留对照和还原记录。")
            }.padding(16)
        }
        .frame(width: 596, height: 628)
        .sheet(item: $review) { request in
            ChoiceSheet(request: request, cancel: { if review?.id == request.id { review = nil } }) {
                commit(request)
            }.id(request.id)
        }
        .task(id: scanID) { await readProviders(scanID) }
        .onChange(of: phase) { _, current in
            if current == .active && !applying { rescan() }
        }
        .onDisappear {
            review = nil
            check = Acceptance()
            message = ""
        }
    }

    private func rescan() {
        guard !applying else { return }
        review = nil
        checking = true
        stable = false
        scanID = UUID()
    }

    @MainActor private func readProviders(_ id: UUID) async {
        guard id == scanID, !applying else { return }
        checking = true
        stable = false
        let before = snapshot
        var samples = NativeSamples()
        #if HARVEY_UI_FIXTURE
        boot = Hardware.fixtureBoot
        #else
        boot = RestartReview.currentBoot()
        #endif
        restart = RestartReview(defaults: .standard)
        while !samples.complete {
            if samples.count > 0 {
                do { try await Task.sleep(for: .milliseconds(500)) } catch { return }
            }
            let current = await Task.detached(priority: .userInitiated) {
                Hardware.updatingProvider(Snapshot())
            }.value
            guard !Task.isCancelled, id == scanID, !applying else { return }
            samples.accept(current, baseline: before)
        }
        if samples.changed || !samples.stable {
            review = nil
            check = Acceptance()
            message = samples.stable ? "扩展记录已变化，请按当前界面重新核对。" : ""
        }
        snapshot = samples.last
        stable = samples.stable
        checking = false
    }

    @ViewBuilder private func restartPanel(_ state: Snapshot) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(stable ? restart.summary(state, boot: boot) :
                     (checking ? "正在重新读取…" : "记录仍在变化，请稍后重新读取。"))
                    .font(.callout.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("restart-summary")
                Spacer()
                if restart.hasRecord {
                    Button("删除对照") {
                        let ok = RestartReview.forget(defaults: .standard)
                        restart = RestartReview(defaults: .standard)
                        message = ok ? "已删除对照。未清除原偏好还原记录。" : "删除失败，请稍后再试。"
                    }.accessibilityIdentifier("forget-review")
                } else {
                    Button("保存重启前状态") {
                        let ok = RestartReview.save(state, boot: boot, defaults: .standard)
                        restart = RestartReview(defaults: .standard)
                        message = ok ? "已保存到本机。重启后请重新打开 Harvey Session。" : "未能保存对照。"
                    }.disabled(!stable).accessibilityIdentifier("save-review")
                }
            }
            if let prior = restart.previous {
                Text("保存时 · " + prior.summary).font(.caption).foregroundStyle(.secondary)
                Text("本次 · " + ProviderRecord(state).summary).font(.caption).foregroundStyle(.secondary)
            } else if !restart.invalid {
                Text("可选。只在本机保存提供方状态和启动标记。已重启也可直接核对。")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }.padding(12).frame(maxWidth: .infinity, alignment: .leading)
            .background(.quaternary, in: RoundedRectangle(cornerRadius: 10))
    }

    @MainActor private func copyReport() {
        guard !busy, stable, let snapshot else { return }
        let report = restart.report(snapshot, boot: boot, evidence: check)
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        message = pasteboard.setString(report, forType: .string) ? "已复制脱敏状态。" : "未能复制，请稍后再试。"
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
                Text("仅在系统列出 ChatGPT 时选 Set Up。Siri AI 中选 Set Up Extensions → ChatGPT → Use Extension。若显示 Qwen，请选 Not Now。")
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

    private func writing(_ state: Snapshot) -> some View {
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
            } else if state.canReviewClassic(check) {
                Text("Write with Siri 无法确认是 ChatGPT 创作。若要试用 Siri Classic，可在系统设置中自行关闭 Siri，再点 Turn On Siri → Use Siri Classic。此操作会暂时停用 Siri，请重新核对扩展和创作框。")
                    .fixedSize(horizontal: false, vertical: true)
                HStack {
                    Button("查看 Siri 模式") { navigate(.siri) }
                        .accessibilityIdentifier("classic-settings")
                    Link("Apple 说明", destination: URL(string: "https://support.apple.com/guide/mac-help/turn-on-and-activate-siri-mchlb66b4ad6/27/mac/27")!)
                }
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
        guard !busy, stable, review?.id == request.id else { return }
        review = nil
        guard snapshot == request.snapshot, check == request.evidence, request.deadline > .now else {
            message = "确认过期或系统状态已变化。没有执行。"
            return
        }
        #if NATIVE_SELECTION || HARVEY_UI_FIXTURE
        applying = true
        stable = false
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
            rescan()
        }
        #endif
    }

    @MainActor private func navigate(_ pane: NativeSettings) {
        guard !busy, stable, review == nil else { return }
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
