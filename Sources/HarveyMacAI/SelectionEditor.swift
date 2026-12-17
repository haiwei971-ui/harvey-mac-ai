import SwiftUI
import HarveyCore

struct SelectionEditor: View {
    @ObservedObject var run: SelectionRun
    @State private var source: String
    @State private var operation: TextOperation
    @State private var language: OutputLanguage = ui("en", "zh") == "zh" ? .chinese : .english
    @State private var backend: Backend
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
        _backend = State(initialValue: a.isEmpty && !b.isEmpty ? .studio : .ollama)
    }

    private var modelID: Binding<String> { backend == .studio ? $studio : $ollama }
    private var valid: Bool {
        !source.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        source.utf8.count <= Model.inputLimit &&
        !modelID.wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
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
                    Picker(ui("Local server", "本机服务"), selection: $backend) {
                        Text("Ollama").tag(Backend.ollama)
                        Text("LM Studio").tag(Backend.studio)
                    }.labelsHidden().frame(width: 112)
                    TextField(ui("Model ID", "模型标识"), text: modelID).textFieldStyle(.roundedBorder)
                    if operation != .polish {
                        Picker(ui("Output", "输出语言"), selection: $language) {
                            Text("简体中文").tag(OutputLanguage.chinese)
                            Text("English").tag(OutputLanguage.english)
                        }.labelsHidden().frame(width: 105)
                    }
                }
                Label(backend.localBase ?? "", systemImage: "desktopcomputer")
                    .font(.caption.monospaced()).foregroundStyle(.secondary)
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
            .onChange(of: backend) { run.reset() }
            .onChange(of: modelID.wrappedValue) { run.reset() }
            HStack {
                Text(ui("Only this text goes to the local service. Check its routing.",
                        "仅发送本次原文。本机服务仍可能自行转发。"))
                    .font(.caption).foregroundStyle(.secondary)
                Spacer()
                if run.busy {
                    ProgressView().controlSize(.small)
                    Button(ui("Cancel", "取消")) { run.reset(cancelled: true) }
                } else {
                    Button(ui("Process locally", "开始处理")) {
                        run.submit(source, operation: operation, language: language,
                                   backend: backend, modelID: modelID.wrappedValue)
                    }.buttonStyle(.borderedProminent).disabled(!valid)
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
