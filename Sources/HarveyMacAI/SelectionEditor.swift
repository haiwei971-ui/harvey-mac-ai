import SwiftUI
import HarveyCore

struct SelectionEditor: View {
    @ObservedObject var run: SelectionRun
    @State private var source: String
    @State private var operation: TextOperation
    @State private var language: OutputLanguage = ui("en", "zh") == "zh" ? .chinese : .english
    @State private var provider: Provider
    @State private var deepSeek: String
    @State private var customName: String
    private let customBase: String
    @State private var confirmSend = false
    @State private var ollama: String
    @State private var studio: String

    init(run: SelectionRun, text: String, operation: TextOperation) {
        self.run = run
        _source = State(initialValue: text)
        _operation = State(initialValue: operation)
        let a = UserDefaults.standard.string(forKey: "ollama.model") ?? ""
        let b = UserDefaults.standard.string(forKey: "studio.model") ?? ""
        _ollama = State(initialValue: a)
        _studio = State(initialValue: b)
        let prefs = UserDefaults.standard
        _deepSeek = State(initialValue: prefs.string(forKey: DeepSeek.preference) ?? DeepSeek.flash.rawValue)
        _customName = State(initialValue: prefs.string(forKey: "remote.model") ?? "")
        customBase = prefs.string(forKey: "remote.base") ?? ""
        // Every new Services invocation starts local, regardless of the menu tab.
        _provider = State(initialValue: a.isEmpty && !b.isEmpty ? .studio : .ollama)
    }

    private var modelID: Binding<String> {
        switch provider {
        case .deepSeek: return $deepSeek
        case .custom: return $customName
        case .ollama: return $ollama
        case .studio: return $studio
        }
    }

    private var selected: Model? { try? provider.model(name: modelID.wrappedValue, custom: customBase) }
    private var remote: Bool { provider.backend == .remote }
    private var destination: String {
        if provider == .custom {
            return (try? Model.remoteURL(customBase))?.absoluteString ??
                ui("Save your API in the menu first.", "请先在菜单栏保存自有 API。")
        }
        return provider.address(custom: customBase)
    }
    private var valid: Bool {
        !source.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        source.utf8.count <= Model.inputLimit &&
        selected != nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 12) {
                Picker(ui("Action", "处理方式"), selection: $operation) {
                    Text(ui("Translate", "翻译")).tag(TextOperation.translate)
                    Text(ui("Polish", "润色")).tag(TextOperation.polish)
                    Text(ui("Summarize", "摘要")).tag(TextOperation.summarize)
                }.labelsHidden().pickerStyle(.segmented)
                HStack {
                    ProviderPicker(provider: $provider).frame(width: 122)
                    ModelPicker(provider: provider, name: modelID)
                    if operation != .polish {
                        Picker(ui("Output", "输出语言"), selection: $language) {
                            Text("简体中文").tag(OutputLanguage.chinese)
                            Text("English").tag(OutputLanguage.english)
                        }.labelsHidden().frame(width: 105)
                    }
                }
                Label(destination, systemImage: remote ? "network" : "desktopcomputer")
                    .font(.caption.monospaced()).foregroundStyle(remote ? Color.orange : Color.secondary)
                HStack {
                    Text(ui("Source", "原文")).font(.headline)
                    Spacer()
                    Text("\(source.utf8.count) / 65536 B").font(.caption.monospacedDigit())
                        .foregroundStyle(source.utf8.count > Model.inputLimit ? Color.red : Color.secondary)
                }
                TextEditor(text: $source).font(.body).padding(6)
                    .frame(minHeight: 100, idealHeight: 140)
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.secondary.opacity(0.25)))
            }
            .disabled(run.busy)
            .onChange(of: source) { run.reset() }
            .onChange(of: operation) { run.reset() }
            .onChange(of: language) { run.reset() }
            .onChange(of: provider) { run.reset() }
            .onChange(of: modelID.wrappedValue) { run.reset() }
            HStack {
                Text(remote ? ui("Only the edited text and task will be sent. Charges may apply.",
                                 "仅发送当前原文和任务指令，可能产生费用。")
                        : ui("Only this text goes to the local service. Check its routing.",
                        "仅发送本次原文。本机服务仍可能自行转发。"))
                    .font(.caption).foregroundStyle(.secondary)
                Spacer()
                if run.busy {
                    ProgressView().controlSize(.small)
                    Button(ui("Cancel", "取消")) { run.reset(cancelled: true) }
                } else {
                    Button(remote ? ui("Send remotely…", "发送到远程…") : ui("Process locally", "开始处理")) {
                        if remote {
                            confirmSend = true
                        } else if let model = selected, model.backend.localBase != nil {
                            run.submit(source, operation: operation, language: language, model: model)
                        }
                    }.buttonStyle(.borderedProminent).disabled(!valid)
                        .confirmationDialog(ui("Send this text to the API?", "向此 API 发送当前原文？"),
                                            isPresented: $confirmSend, titleVisibility: .visible,
                                            presenting: selected) { model in
                            Button(ui("Send once", "仅发送本次")) {
                                guard remote, model == selected else { return }
                                run.submit(source, operation: operation, language: language, model: model,
                                           confirmRemote: true)
                            }
                            Button(ui("Cancel", "取消"), role: .cancel) {}
                        } message: { model in
                            Text(verbatim: model.base.absoluteString + "\n" + model.name)
                        }
                }
            }
            Divider()
            HStack {
                Text(ui("Preview", "结果预览")).font(.headline)
                if !run.status.isEmpty {
                    Text(run.status).foregroundStyle(.secondary).font(.callout).textSelection(.enabled)
                }
                Spacer()
                Button(ui("Copy result", "复制结果")) { run.copy() }.disabled(run.result.isEmpty)
            }
            ScrollView {
                if run.result.isEmpty {
                    Text(ui("Your original document stays unchanged.", "原文不会被自动替换。"))
                        .foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    Text(verbatim: run.result).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
                }
            }.frame(minHeight: 96, idealHeight: 145)
        }
        .padding(20).frame(minWidth: 530, idealWidth: 590, minHeight: 470, idealHeight: 560)
    }
}
