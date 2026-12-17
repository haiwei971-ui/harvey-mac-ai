import SwiftUI
import AppKit
import HarveyCore

struct Panel: View {
    @ObservedObject var draft: PanelDraft
    let openTextTools: () -> Void
    @State private var conversation = Conversation()
    @State private var expiry: Task<Void, Never>?
    @AppStorage("menu.provider") private var provider: Provider = .deepSeek
    @AppStorage(DeepSeek.preference) private var deepSeekName = DeepSeek.flash.rawValue
    @AppStorage(APIShortcut.key) private var apiShortcut = ""
    private var backend: Backend { provider.backend }
    private var activeAddress: String { provider.address(custom: address) }
    private var selected: Model? { try? provider.model(name: modelName.wrappedValue, custom: address) }
    @AppStorage("ollama.model") private var ollamaName = ""
    @AppStorage("studio.model") private var studioName = ""
    @AppStorage("remote.model") private var savedModel = ""
    @AppStorage("remote.base") private var savedBase = ""
    @AppStorage(ShortcutTarget.key) private var shortcut = ""
    private var address: String { draft.address }
    private var secret: String { draft.secret }
    @State private var confirmPreset = false
    @State private var prompt = ""
    @State private var answer = ""
    @State private var status = ""
    @State private var job: Task<Void, Never>?
    @State private var confirmRemoval = false
    @State private var confirmDevice = false

    private var modelName: Binding<String> {
        switch backend {
        case .ollama: return $ollamaName
        case .studio: return $studioName
        case .remote: return provider == .deepSeek ? $deepSeekName : $draft.modelName
        }
    }

    private var destination: String {
        backend.localBase ?? (try? Model.remoteURL(activeAddress))?.absoluteString
            ?? ui("Invalid HTTPS address", "HTTPS 地址无效")
    }

    var body: some View {
        ScrollView {
            content.padding(16)
        }
        .frame(minWidth: 460, idealWidth: 500, minHeight: 390, idealHeight: 640)
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Harvey Mac AI", systemImage: "sparkles").font(.headline)
                Spacer()
                Button(ui("Text Tools", "文本工具"), action: openTextTools).controlSize(.small)
                Button(ui("Quit", "退出")) { NSApplication.shared.terminate(nil) }
                    .buttonStyle(.plain).foregroundStyle(.secondary)
            }
            VStack(alignment: .leading, spacing: 8) {
                ProviderPicker(provider: $provider).pickerStyle(.segmented)
                    .onChange(of: provider) {
                        clear()
                        draft.secret = ""
                    }
                if provider == .custom {
                    customAddress
                }
                ModelPicker(provider: provider, name: modelName)
                    .onChange(of: modelName.wrappedValue) {
                        clear()
                        // Keep the last saved address and its model paired for Text Tools.
                        if provider == .custom, !savedBase.isEmpty, destination == savedBase {
                            savedModel = draft.modelName
                        }
                    }
                if provider != .custom || !address.isEmpty {
                    Label(destination, systemImage: backend == .remote ? "network" : "desktopcomputer")
                        .font(.caption.monospaced()).textSelection(.enabled)
                        .foregroundStyle(backend == .remote ? Color.orange : Color.secondary)
                }
                Text(backend == .remote
                     ? ui("Tests and questions use this API and may incur charges.", "测试和提问将发送至上述 API，可能产生费用。")
                     : ui("Use a downloaded model. The local server controls any onward routing.",
                          "请选择已下载的模型。本机服务仍可能自行转发请求。"))
                    .font(.caption).foregroundStyle(.secondary)
                if backend == .remote {
                    credentials
                    APICommandRow(selected: selected, saved: $apiShortcut, status: $status)
                        .disabled(!secret.isEmpty)
                } else {
                    shortcutSelection
                }
                if backend != .remote && !shortcut.isEmpty {
                    HStack {
                        Text(ui("Using an ad hoc build? Use Run Shell Script.",
                                "临时签名版请用「运行 Shell 脚本」。"))
                            .font(.caption).foregroundStyle(.secondary)
                        Spacer()
                        Button(ui("Copy command", "复制兼容命令")) { copyCommand() }
                            .controlSize(.small)
                            .help(ui("Pass your question via standard input.", "将问题作为标准输入传入。"))
                    }
                }
            }
            .disabled(job != nil)
            Divider()
            HStack {
                Text(ui("Question", "提问")).font(.subheadline.weight(.semibold))
                Spacer()
                Toggle(ui("Remember turns", "多轮对话"), isOn: Binding(
                    get: { conversation.enabled },
                    set: { enabled in
                        clear()
                        conversation.reset(enabled: enabled)
                    }
                )).toggleStyle(.switch).controlSize(.small).disabled(job != nil)
            }
            if conversation.enabled {
                Text(ui("Up to 4 turns · 10 min idle limit", "最多 4 轮 · 闲置 10 分钟清空")
                     + " · \(conversation.count)/4")
                    .font(.caption).foregroundStyle(.secondary)
            }
            TextEditor(text: $prompt)
                .font(.body).frame(height: 66).padding(5)
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.secondary.opacity(0.3)))
                .disabled(job != nil)
            HStack {
                if job != nil {
                    ProgressView().controlSize(.small)
                    Button(ui("Cancel", "取消")) {
                        conversation.cancel()
                        job?.cancel()
                    }
                } else {
                    Button(backend == .remote ? ui("Test", "测试连接") : ui("Check Mac", "本机自检")) {
                        send(test: true)
                    }
                        .help(ui("Send only a fixed test prompt.", "仅发送固定测试语句。"))
                        .disabled(!secret.isEmpty)
                    if backend == .remote {
                        Button(ui("China Mac check", "国行自检")) { confirmDevice = true }
                            .disabled(!secret.isEmpty || selected == nil)
                            .confirmationDialog(ui("Confirm a mainland China Mac purchase?", "确认这台 Mac 购自中国大陆？"),
                                                isPresented: $confirmDevice, titleVisibility: .visible) {
                                Button(ui("Confirm & test API", "确认并测试 API")) { send(test: true, device: true) }
                                Button(ui("Cancel", "取消"), role: .cancel) {}
                            } message: {
                                Text(verbatim: destination + "\n" + modelName.wrappedValue + "\n" +
                                     ui("A fixed Chinese question may incur a charge. Drafts, history and device details are excluded.",
                                        "仅发送固定中文问题，可能产生费用。不发送草稿、历史或设备信息。"))
                            }
                    } else if backend == .ollama {
                        Button(ui("China Mac", "国行对照")) { confirmDevice = true }
                            .confirmationDialog(ui("Check a Mac purchased in mainland China?",
                                                   "确认这台 Mac 购自中国大陆？"),
                                                isPresented: $confirmDevice, titleVisibility: .visible) {
                                Button(ui("Confirm and test Gemma 3", "确认并测试 Gemma 3")) {
                                    send(test: true, device: true)
                                }
                                Button(ui("Cancel", "取消"), role: .cancel) {}
                            } message: {
                                Text(ui("Uses installed gemma3:1b on local Ollama and a fixed question. No device ID, draft or history is sent.",
                                        "仅向本机 Ollama 中预装的 gemma3:1b 发送固定问题。不发送设备标识、草稿或历史。"))
                            }
                    }
                    Button(ui("Clear", "清空")) { clear() }
                    Spacer()
                    Button(backend == .remote ? ui("Send remotely", "发送到远程") : ui("Ask", "提问")) {
                        send(test: false)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !secret.isEmpty)
                }
            }
            if !status.isEmpty {
                Text(status).font(.callout).foregroundStyle(.secondary).textSelection(.enabled)
            }
            if !answer.isEmpty {
                Divider()
                ScrollView {
                    Text(verbatim: answer).textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }.frame(height: 150)
            }
        }
        .onReceive(draft.didClose) {
            clear()
            confirmPreset = false
            confirmRemoval = false
            confirmDevice = false
        }
    }

    private var shortcutSelection: some View {
        HStack {
            if let pinned = try? ShortcutTarget(saved: shortcut) {
                let service = pinned.model.backend == .ollama ? "Ollama" : "LM Studio"
                Text(verbatim: "Siri · \(service) / \(pinned.model.name)")
                    .lineLimit(1).truncationMode(.middle).help(pinned.model.name)
            } else {
                Text(ui("Siri · No local model", "Siri · 未设置本机模型"))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if !shortcut.isEmpty {
                Button(ui("Unlink", "解除绑定")) { shortcut = ""; status = "" }
            }
            if backend.localBase != nil {
                Button(ui("Set for Siri", "设为 Siri 模型")) {
                    do {
                        let target = try ShortcutTarget(backend: backend, name: modelName.wrappedValue)
                        shortcut = try target.encode()
                        status = ui("Local model saved for Shortcuts.", "已为快捷指令保存本机模型。")
                    } catch { status = explain(error) }
                }.disabled(modelName.wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }.font(.caption).controlSize(.small)
    }

    private func copyCommand() {
        guard let path = Bundle.main.executableURL?.path else { return }
        let command = ShortcutTarget.shellCommand(executable: path)
        let clipboard = NSPasteboard.general
        clipboard.clearContents()
        status = clipboard.setString(command, forType: .string)
            ? ui("Copied. Pass input to stdin.", "已复制。请将输入传递至标准输入。")
            : ui("Could not copy the command.", "复制失败。")
    }

    private var customAddress: some View {
        HStack {
            TextField(ui("HTTPS base URL", "HTTPS 基础地址"), text: $draft.address)
                .textFieldStyle(.roundedBorder)
                .accessibilityIdentifier("custom-base")
                .onChange(of: address) { clear() }
            Button(ui("Use OpenAI", "填入 OpenAI")) {
                if address.isEmpty && draft.modelName.isEmpty && secret.isEmpty {
                    draft.useOpenAI()
                } else {
                    confirmPreset = true
                }
            }
            .confirmationDialog(ui("Fill the OpenAI address and model?", "填入 OpenAI 地址和模型？"),
                                isPresented: $confirmPreset, titleVisibility: .visible) {
                Button(ui("Use OpenAI", "填入 OpenAI")) { draft.useOpenAI() }
                Button(ui("Cancel", "取消"), role: .cancel) {}
            } message: {
                Text(ui("This replaces the current fields. Changing the destination clears the unsaved key. Saved keys stay in Keychain.",
                        "将替换当前地址和模型。切换地址会清空未保存的密钥。已存入钥匙串的密钥不受影响。"))
            }
        }
    }

    private var credentials: some View {
        VStack(alignment: .leading, spacing: 8) {
            SecureField(ui("New API key", "新 API 密钥"), text: $draft.secret)
                .accessibilityIdentifier("new-api-key")
            HStack {
                Button(ui("Save key", "保存到钥匙串")) { changeKey(remove: false) }
                    .disabled(secret.isEmpty)
                Button(ui("Remove key", "移除密钥"), role: .destructive) { confirmRemoval = true }
                    .confirmationDialog(ui("Remove the key for this address?", "移除此地址的密钥？"),
                                        isPresented: $confirmRemoval, titleVisibility: .visible) {
                        Button(ui("Remove", "移除"), role: .destructive) { changeKey(remove: true) }
                    } message: { Text(destination) }
            }
        }.textFieldStyle(.roundedBorder)
    }

    private func changeKey(remove: Bool) {
        do {
            let base = try Model.remoteURL(activeAddress)
            if !remove {
                // Check the credential before invalidating an existing command.
                let check = try Model(backend: .remote, name: "validation", remoteBase: activeAddress)
                _ = try check.request(prompt: "validation", key: secret)
            }
            let revoke = apiShortcut.hasPrefix(base.absoluteString + "\n")
            if revoke {
                try Keychain.remove(for: Keychain.apiBinding)
                apiShortcut = ""
            }
            if remove {
                try Keychain.remove(for: base)
                clear()
                if savedBase == base.absoluteString {
                    savedBase = ""
                    savedModel = ""
                }
                status = ui("Key removed.", "密钥已移除。")
            } else {
                try Keychain.save(secret, for: base)
                clear()
                if provider == .custom {
                    savedBase = base.absoluteString
                    savedModel = draft.modelName
                }
                status = ui("Saved to Keychain.", "已保存到钥匙串。")
            }
            if revoke {
                status += ui(" Rebind your API command.", " 原 API 命令已停用。")
            }
            draft.secret = ""
        } catch { status = explain(error) }
    }

    private func clear() {
        job?.cancel()
        expiry?.cancel()
        expiry = nil
        conversation.reset()
        prompt = ""
        answer = ""
        status = ""
    }

    private func scheduleExpiry() {
        expiry?.cancel()
        guard let deadline = conversation.deadline else { return }
        expiry = Task { @MainActor in
            do { try await ContinuousClock().sleep(until: deadline) } catch { return }
            guard !Task.isCancelled, conversation.expire() else { return }
            answer = ""
            prompt = ""
            status = ui("History cleared after 10 minutes.", "闲置 10 分钟，已清空对话。")
        }
    }

    private func send(test: Bool, device: Bool = false) {
        guard job == nil else { return }
        answer = ""
        status = ""
        let question = test ? "Reply with OK." : prompt
        do {
            if device && backend == .ollama {
                guard test, backend == .ollama else { return }
                job = Task { @MainActor in
                    defer { job = nil }
                    do {
                        let report = try await DeviceProbe.run(confirmedMainlandPurchase: true)
                        try Task.checkCancellation()
                        answer = report
                        status = ui("Gemma 3 responded. This tests the app only.",
                                    "本机 Gemma 3 已回应。本次仅验证应用调用。")
                    } catch {
                        status = Task.isCancelled ? ui("Cancelled.", "已取消。") : explain(error)
                    }
                }
                return
            }
            let model = try provider.model(name: modelName.wrappedValue, custom: address)
            let key = model.backend == .remote ? try Keychain.read(for: model.base) : nil
            let turn = test ? nil : try conversation.begin(question, for: model)
            if !test { scheduleExpiry() }
            job = Task { @MainActor in
                defer {
                    job = nil
                    if !test { scheduleExpiry() }
                }
                do {
                    if device, test, let key {
                        let report = try await RemoteCheck.run(model: model, key: key, confirmedMainlandPurchase: true)
                        try Task.checkCancellation()
                        answer = report
                        status = ui("API returned the expected Chinese term.", "API 已返回预期中文词。")
                        return
                    }
                    if test && model.backend.localBase != nil {
                        let check = try await LocalCheck.run(model)
                        try Task.checkCancellation()
                        status = check.hasHan
                            ? ui("Reply contains Han characters.", "已收到包含汉字的回答。")
                            : ui("Connected, but no Han characters in reply.", "模型已连接，回答中未检测到汉字。")
                        answer = check.report
                        return
                    }
                    if let turn {
                        let text = try await Chat.answer(turn, key: key)
                        try Task.checkCancellation()
                        guard conversation.finish(turn, answer: text) else { return }
                        answer = text
                        if conversation.enabled { prompt = "" }
                    } else {
                        _ = try await Chat.ask(model, prompt: question, key: key)
                        try Task.checkCancellation()
                        status = ui("Model returned text.", "模型已返回文本。")
                    }
                } catch {
                    if !test { conversation.cancel() }
                    status = Task.isCancelled ? ui("Cancelled.", "已取消。") : explain(error)
                }
            }
        } catch { status = explain(error) }
    }
}
