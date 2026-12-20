import AppKit
import SwiftUI

private struct ConsentView: View {
    @ObservedObject var model: LabModel
    let item: Proposal
    @State private var consent = false
    private var sessionOnly: Bool { item.change == .reloadSession }
    private var detail: String {
        if item.change.partnerChange { return "只改当前用户的选项或 Harvey 还原记录，无需管理员密码。请核对本次操作。" }
        if sessionOnly { return "仅本次有效。无需密码，不更改系统资格、区码或定位，也不会自动重试。" }
        return "仅本次有效。系统组件来自 MacOverseas 和 enableMacosAI。若需要密码，请仅在 macOS 系统授权窗口中输入。"
    }
    private var acknowledgement: String {
        if item.change.partnerChange { return "已了解影响，仅确认本次操作" }
        return sessionOnly ? "已保存工作，同意中断当前智能任务" : "已了解影响，已做好备份，仅确认此项"
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Label(item.change.rawValue, systemImage: "exclamationmark.triangle.fill")
                .symbolRenderingMode(.multicolor).font(.title2.bold())
            Text(item.change.impact).fixedSize(horizontal: false, vertical: true)
            Text(detail)
                .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Toggle(acknowledgement, isOn: $consent)
                .accessibilityIdentifier("consent")
            HStack {
                Spacer()
                Button("取消") { model.proposal = nil }.keyboardShortcut(.cancelAction)
                Button(item.change.partnerChange ? "确认本次更改" : (sessionOnly ? "仅刷新本次" : "继续并请求授权"), role: .destructive) {
                    model.confirm(item, consented: consent)
                }.disabled(!consent).accessibilityIdentifier("authorize")
            }
        }.padding(24).frame(width: 430)
        .task(id: item.id) {
            do { try await Task.sleep(until: item.expires, clock: .continuous) } catch { return }
            model.expire(item)
        }
    }
}

struct LabView: View {
    @ObservedObject var model: LabModel
    let quitAnyway: () -> Void
    @State private var details = false
    private var check: Acceptance { model.evidence }

    private enum Pane: String {
        case privacy = "com.apple.settings.PrivacySecurity.extension"
        case siri = "com.apple.Siri-Settings.extension"
        case language = "com.apple.Localization-Settings.extension"
        case restrictions = "com.apple.Screen-Time-Settings.extension?path=content-and-privacy"
        var path: String {
            switch self {
            case .privacy: return "隐私与安全性"
            case .siri: return "Apple 智能与 Siri"
            case .language: return "通用 → 语言与地区"
            case .restrictions: return "屏幕时间 → 内容与隐私 → 智能与 Siri"
            }
        }
    }
    private func openSettings(_ pane: Pane = .siri) {
        guard let url = URL(string: "x-apple.systempreferences:" + pane.rawValue), NSWorkspace.shared.open(url) else {
            model.notice = Notice(.warning, "请手动打开系统设置 → " + pane.path)
            return
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Image(systemName: "waveform").font(.title.weight(.semibold)).foregroundStyle(.white)
                    .frame(width: 44, height: 44).background(LinearGradient(colors: [.teal, .indigo], startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 13))
                VStack(alignment: .leading, spacing: 3) {
                    HStack {
                        Text("Siri 与 ChatGPT").font(.title2.bold())
                        Text("\(Edition.display) (\(Edition.build))").font(.caption.weight(.medium)).foregroundStyle(.secondary)
                    }
                    #if HARVEY_UI_FIXTURE
                    Text("模拟界面 · 非真机验收结果").font(.callout.weight(.semibold)).foregroundStyle(.orange)
                    #else
                    Text("macOS 原生扩展 · 需在系统界面确认").font(.callout).foregroundStyle(.secondary)
                    #endif
                }
                Spacer()
                if model.busy { ProgressView().controlSize(.small) }
                Button { model.scan() } label: { Label("重新检测", systemImage: "arrow.clockwise") }
                    .keyboardShortcut("r").disabled(model.busy).accessibilityIdentifier("scan")
            }.padding(.horizontal, 22).padding(.vertical, 16)
            Divider()
            if let action = model.working {
                VStack(alignment: .leading, spacing: 8) {
                    Text("正在处理「\(action.rawValue)」").font(.headline)
                    if model.closeRequested {
                        Text("系统可能仍在写入。退出应用不会撤销授权，也可能使操作中断。建议等待本次操作完成。")
                        HStack {
                            Button("继续等待") { model.closeRequested = false }
                            Button("仍然退出", role: .destructive, action: quitAnyway)
                        }
                    } else if action.partnerChange {
                        Text("正在核对当前用户的偏好和还原记录。无需输入密码。")
                    } else if action == .reloadSession {
                        Text("正在等待当前用户的智能服务响应。无需输入密码。")
                    } else {
                        Text("请查看 macOS 的授权提示。可在授权窗口取消，已开始写入时请等待完成。")
                    }
                }.padding(12).frame(maxWidth: .infinity, alignment: .leading).background(.orange.opacity(0.12))
            } else if let notice = model.notice {
                HStack(alignment: .top) {
                    Image(systemName: notice.kind == .failure ? "xmark.circle.fill" : "info.circle.fill")
                        .foregroundStyle(notice.kind == .failure ? Color.red : Color.accentColor)
                    Text(notice.text).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                    Spacer()
                    Button { model.notice = nil } label: { Image(systemName: "xmark") }
                        .buttonStyle(.plain).accessibilityLabel("关闭提示")
                }.padding(14).background(.quaternary.opacity(0.6))
            }
            ScrollView {
                if let s = model.state {
                    VStack(alignment: .leading, spacing: 14) {
                        // Once the user has checked Siri, put the interactive controls
                        // above the hardware summary. Keep any warnings in view.
                        let summaryFirst = check.observed == .unchecked || s.caution != nil
                        if summaryFirst { summary(s) }
                        settings(s)
                        if check.observed == .enabled { verify }
                        if s.allows(.reloadSession, observed: check.observed, composer: check.composer) {
                            sessionReload(s)
                        }
                        if check.observed != .enabled && check.observed != .unchecked {
                            if s.supported { writingTools }
                            if check.observed.missingChatGPT && s.offersExperiment(check.observed, composer: check.composer) { experiments(s) }
                        }
                        if !summaryFirst { summary(s) }
                        if s.owned || s.locationStore { recovery(s) }
                    }.padding(.horizontal, 22).padding(.vertical, 16)
                } else { Text("正在检查本机环境与组件…").padding(35) }
            }.disabled(model.busy)
            // Keep both actions outside the scrolling form. A new status notice or
            // collapsing Compose section must not move the next action under the footer.
            if let s = model.state,
               s.partner.backup != .none || s.allows(.chooseChatGPT, observed: check.observed, composer: check.composer) {
                Divider()
                partnerOptions(s).disabled(model.busy)
            }
            Divider()
            HStack(spacing: 16) {
                Link("风险与还原", destination: URL(string: "https://github.com/haiwei971-ui/harvey-mac-ai/blob/experimental/siri-lab/Lab/README.md")!)
                Link("Apple 说明", destination: URL(string: "https://support.apple.com/zh-hans/guide/mac-help/mchlfc5cf131/27/mac/27")!)
                Spacer()
                Button { model.copy(.report) } label: {
                    Label(model.copied == .report ? "已复制" : "复制脱敏状态", systemImage: model.copied == .report ? "checkmark" : "doc.on.doc")
                }.disabled(model.busy || model.state == nil).help("仅复制状态分类与手动验收结果，不含密码、账户或坐标。")
            }.font(.callout).padding(.horizontal, 22).padding(.vertical, 13)
        }
        .frame(minWidth: 530, idealWidth: 610, minHeight: 460, idealHeight: 655)
        .sheet(item: $model.proposal) { item in ConsentView(model: model, item: item).id(item.id) }
        .onChange(of: model.evidence) { model.copied = nil }
    }

    private func summary(_ s: Snapshot) -> some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 16) {
                metric("系统版本", s.versionText, "desktopcomputer")
                Divider()
                metric("当前区码", s.region.rawValue, "globe")
                Divider()
                metric("设备端模型接口", s.readiness.rawValue, "cpu")
            }.fixedSize(horizontal: false, vertical: true)
            if s.readiness == .ineligible {
                Text("系统未向 Harvey 提供设备端模型。这个结果不能判断 Siri 是否提供 ChatGPT。")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("model-limit")
            }
            Divider()
            DisclosureGroup(isExpanded: $details) {
                Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 6) {
                    GridRow { Text("系统保护"); Text(s.protection.rawValue + " · 未检测启动安全等级") }
                    GridRow { Text("模型接口返回"); Text(s.readiness.reason).font(.callout.monospaced()) }
                    GridRow { Text("写作工具支持"); Text(model.writingSupport.rawValue + " · 需另行实测") }
                    GridRow { Text("本机组件"); Text(s.ownershipLabel) }
                    GridRow { Text("包内校验"); Text("区码 \(s.regionAssetsOK ? "通过" : "异常") · 定位 \(s.locationAssetsOK ? "通过" : "异常")") }
                    GridRow { Text("系统资格线索"); Text(s.eligibility.hint) }
                    GridRow { Text("语言线索"); Text(s.eligibility.language.rawValue) }
                    GridRow { Text("访问限制"); Text(s.partner.access.summary).fixedSize(horizontal: false, vertical: true) }
                    GridRow { Text("扩展地区线索"); Text(s.providerHint).fixedSize(horizontal: false, vertical: true) }
                    GridRow { Text("系统扩展记录"); Text(s.partner.summary).fixedSize(horizontal: false, vertical: true) }
                }.frame(maxWidth: .infinity, alignment: .leading).padding(.top, 6)
            } label: {
                Text("检测详情").font(.callout.weight(.medium))
            }
            if let alert = s.caution {
                Label(alert, systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }.card()
    }

    private func metric(_ label: String, _ value: String, _ icon: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(label, systemImage: icon).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.body.weight(.semibold)).lineLimit(2).minimumScaleFactor(0.88)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private func settings(_ s: Snapshot) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(check.verdict.rawValue, systemImage: check.confirmed ? "checkmark.circle.fill" : "info.circle")
                .font(.callout.weight(.medium)).foregroundStyle(check.confirmed ? Color.green : Color.primary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("native-verdict")
            HStack {
                Text("Siri 扩展").font(.headline)
                Spacer()
                Button("打开 Siri 设置") { openSettings() }
            }
            if check.observed == .unchecked {
                Text("查看「Apple 智能与 Siri → 扩展」。若显示 Set Up Extensions，先打开扩展列表。")
                    .foregroundStyle(.secondary)
            }
            HStack {
                Picker("设置页显示", selection: $model.evidence.observed) {
                    ForEach(Observation.allCases, id: \.self) { status in Text(status.rawValue).tag(status) }
                }.accessibilityIdentifier("observation")
                Spacer()
                switch s.review(check) {
                case .restrictions:
                    Button("查看屏幕时间限制") { openSettings(.restrictions) }
                case .language:
                    Button("打开语言与地区") { openSettings(.language) }
                case .serviceRegion:
                    Link("ChatGPT 支持地区", destination: URL(string: "https://help.openai.com/en/articles/7947663-chatgpt-supported-countries")!)
                        .accessibilityIdentifier("supported-regions")
                case nil: EmptyView()
                }
            }
            if s.caution != s.next(check) && check.observed != .enabled {
                Text(s.next(check)).font(.callout).fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(11)
                    .background(Color.accentColor.opacity(0.08), in: RoundedRectangle(cornerRadius: 9))
                    .accessibilityIdentifier("next-step")
            }
        }.card()
    }

    private var writingTools: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("写作工具").font(.headline)
                Spacer()
                Text("AppKit · " + model.writingSupport.rawValue).font(.callout).foregroundStyle(.secondary)
                nativeButton
            }
            compose
            Divider()
            Text(check.proofread.guidance).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
            HStack {
                Picker("校对结果", selection: $model.evidence.proofread) {
                    ForEach(Proofread.allCases, id: \.self) { result in Text(result.rawValue).tag(result) }
                }.accessibilityIdentifier("proofread")
                Spacer()
                Button(model.copied == .sample ? "已复制测试段落" : "复制测试段落") { model.copy(.sample) }
                    .accessibilityIdentifier("copy-sample")
                    .help("将一段虚构的英文示例写入剪贴板，不会读取备忘录或自动运行校对。")
            }
        }.card()
    }

    private var nativeButton: some View {
        Button("系统写作面板…") { model.editor.open() }.accessibilityIdentifier("native-editor")
    }

    private var compose: some View {
        VStack(alignment: .leading, spacing: 6) {
            Picker("创作入口", selection: $model.evidence.composer) {
                ForEach(ComposeProvider.allCases, id: \.self) { provider in Text(provider.rawValue).tag(provider) }
            }.accessibilityIdentifier("composer")
            Text(check.composer.hint).font(.callout).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("compose-hint")
        }
    }

    private func partnerOptions(_ state: Snapshot) -> some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text("系统提供方偏好 · 实验").font(.headline)
                Text(state.partner.backup == .none ? "先保存千问偏好。不会开启扩展，能否启用由 macOS 决定。" : state.partner.recoveryHelp)
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }.frame(maxWidth: .infinity, alignment: .leading)
            if state.partner.backup == .none {
                option(.chooseChatGPT, state).fixedSize()
            } else if state.partner.canRestore {
                option(.restorePartner, state).fixedSize()
            } else if state.allows(.clearPartnerBackup, observed: check.observed) {
                option(.clearPartnerBackup, state).fixedSize()
            }
        }.padding(.horizontal, 22).padding(.vertical, 12)
    }

    private func sessionReload(_ state: Snapshot) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            Label("用户缓存仍指向大陆", systemImage: "arrow.clockwise.circle")
                .font(.headline)
            if model.reloadRequested {
                Text("本次运行已尝试刷新。请在 Siri 设置和备忘录中重新查看提供方，无需重复操作。")
            } else {
                Text("可让当前用户的智能服务重新读取系统配置。正在进行的写作或 Siri 请求可能中断。刷新无法指定 ChatGPT。")
                    .fixedSize(horizontal: false, vertical: true)
                option(.reloadSession, state)
            }
        }.card()
    }

    private func experiments(_ state: Snapshot) -> some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack {
                Label("系统实验", systemImage: "exclamationmark.triangle.fill").symbolRenderingMode(.multicolor).font(.headline)
                Spacer()
                Button("隐私与安全性") { openSettings(.privacy) }
            }
            Text("第三方内核扩展需要降低启动安全性，可能影响启动、系统更新和 iPhone / iPad 应用。请先备份。")
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                if !state.owned { option(.install, state) }
                else { option(.refresh, state); option(.locate, state) }
            }
            Text("每项单独确认。安装含开机加载项，定位实验影响整台 Mac。")
                .font(.caption).foregroundStyle(.secondary)
        }.card()
    }

    private var verify: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(check.confirmed ? "两项均已手动确认" : "在系统中验收（手动）").font(.headline)
                .accessibilityIdentifier(check.confirmed ? "native-pass" : "native-incomplete")
            Text("唤起 Siri，说「问 ChatGPT，十二加七是多少？」核对答案 19 和来源。")
            Toggle("系统 Siri 已标明 ChatGPT 并返回正确回答", isOn: $model.evidence.siri)
            Divider()
            HStack(alignment: .top) {
                compose
                Spacer()
                Button("打开备忘录") {
                    let notes = URL(fileURLWithPath: "/System/Applications/Notes.app", isDirectory: true)
                    if !NSWorkspace.shared.open(notes) {
                        model.notice = Notice(.warning, "未能打开备忘录，请手动打开并核对系统创作框。")
                    }
                }.accessibilityIdentifier("open-notes")
                    .help("仅打开系统备忘录，不读取、粘贴或发送内容。")
            }
            if check.canVerifyWriting {
                Text("在备忘录中选取「明天下午三点开会」，用系统写作工具中的 ChatGPT 撰写邀请函，核对时间。")
            }
            Toggle("备忘录的系统创作框已用 ChatGPT 生成邀请函", isOn: $model.evidence.writing)
                .disabled(!check.canVerifyWriting)
            Text("请仅在结果明确标注 ChatGPT 时勾选。关闭窗口或重新检测会清空记录。").font(.caption).foregroundStyle(.secondary)
        }.card()
    }

    private func recovery(_ s: Snapshot) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            Label("还原", systemImage: "arrow.uturn.backward.circle").font(.headline)
            if s.locationStore {
                Text("检测到定位存储目录，需授权才能核实有无备份。请先检查并还原定位，再考虑卸载。")
            }
            HStack {
                if s.locationStore { option(.restore, s) }
                if s.owned { option(.remove, s) }
            }
            Text("卸载后需重启，再手动恢复安全策略。删除应用不会撤销变更。").font(.caption).foregroundStyle(.secondary)
        }.card()
    }

    private func option(_ action: Change, _ s: Snapshot) -> some View {
        Button(action.rawValue + "…") { model.propose(action) }
            .disabled(!s.allows(action, observed: check.observed, composer: check.composer))
            .accessibilityIdentifier("change-" + action.rawValue)
    }
}

private extension View {
    func card() -> some View {
        padding(15).frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(.quaternary, lineWidth: 1))
    }
}
