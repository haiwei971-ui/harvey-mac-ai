import AppKit
import SwiftUI

struct SendReview: Identifiable {
    let id = UUID()
    let route: GPTRoute
    let prompt: String
    let deadline = ContinuousClock.now.advanced(by: .seconds(120))
}

@MainActor
final class GPTWorkspace: NSObject, ObservableObject, NSWindowDelegate {
    @Published private(set) var route: GPTRoute? = GPTRoute.current
    @Published var selection = GPTTask.ask { didSet { if oldValue != selection { invalidateAnswer() } } }
    @Published var input = "" { didSet { if oldValue != input { invalidateAnswer() } } }
    @Published var requirements = "" { didSet { if oldValue != requirements { invalidateAnswer() } } }
    @Published var secret = ""
    @Published var review: SendReview?
    @Published private(set) var answer = ""
    @Published private(set) var status = ""
    @Published private(set) var working = false
    @Published var useAPI = false
    private var window: NSWindow?
    private var task: Task<Void, Never>?
    private var operation: UUID?
    private var canClose = true
    var occupied: Bool { working || review != nil || !input.isEmpty || !requirements.isEmpty || !answer.isEmpty || !secret.isEmpty }

    private func invalidateAnswer() {
        if !answer.isEmpty {
            answer = ""
            status = "原文或任务已变更，已清除旧回答。"
        }
    }

    func open() {
        if window == nil {
            let panel = NSWindow(contentViewController: NSHostingController(rootView: GPTWorkspaceView(work: self)))
            panel.title = "Harvey · 提问与写作"
            panel.styleMask = [.titled, .closable, .miniaturizable, .resizable]
            panel.isRestorable = false
            panel.isReleasedWhenClosed = false
            panel.tabbingMode = .disallowed
            panel.delegate = self
            panel.setContentSize(NSSize(width: 610, height: 640))
            panel.center()
            window = panel
        }
        if window?.isMiniaturized == true { window?.deminiaturize(nil) }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }

    func accept(_ text: String, action: GPTTask) throws {
        guard !occupied else { throw GPTProblem.busy }
        _ = try action.prompt(text)
        selection = action
        input = text
        status = "已接收选中文字，尚未发送。"
        open()
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool { canClose }
    func windowWillClose(_ notification: Notification) {
        guard let closing = notification.object as? NSWindow, closing === window else { return }
        reset()
        secret = ""
        selection = .ask
        window = nil
    }

    private func run(_ action: @escaping @MainActor () async throws -> Void) {
        guard !working else { return }
        let id = UUID()
        working = true
        operation = id
        status = ""
        task = Task {
            defer {
                if operation == id { working = false; operation = nil; task = nil; canClose = true }
            }
            do { try Task.checkCancellation(); try await action() }
            catch where operation != id { return }
            catch { status = (error as? GPTProblem)?.errorDescription ?? "操作已停止，请核对设置。" }
        }
    }

    func connect() {
        guard !working, route == nil else { return }
        if useAPI {
            let key = secret.trimmingCharacters(in: .whitespacesAndNewlines)
            secret = ""
            canClose = false
            run {
                let id = UUID()
                try await Task.detached { try GPTVault.save(key, id: id) }.value
                self.bind(.api(id))
            }
        } else {
            run {
                let id = try await GPTShortcut.discover()
                try Task.checkCancellation()
                self.bind(.shortcut(id))
            }
        }
    }
    private func bind(_ destination: GPTRoute) {
        UserDefaults.standard.set(destination.stored, forKey: GPTRoute.preference)
        route = destination
        status = "已绑定，尚未发送问题。"
    }
    func unlink() {
        guard !working, review == nil, let old = route else { return }
        UserDefaults.standard.removeObject(forKey: GPTRoute.preference)
        route = nil
        reset()
        if case .api = old {
            canClose = false
            run {
                do {
                    try await Task.detached { try GPTVault.remove() }.value
                    self.status = "已断开并删除密钥。"
                } catch {
                    self.status = "已断开。删除失败，可在钥匙串访问中搜索 harvey-siri-lab.openai 手动清理。"
                }
            }
        } else { status = "已断开，原快捷指令仍在。" }
    }
    func prepare() {
        guard !working, review == nil, let route else { return }
        do {
            let body = try selection.prompt(input, instruction: requirements)
            review = SendReview(route: route, prompt: body)
        } catch { status = GPTProblem.badInput.localizedDescription }
    }
    func confirm(_ item: SendReview) {
        guard !working, review?.id == item.id else { return }
        review = nil
        guard item.deadline > .now, route == item.route, route == GPTRoute.current,
              item.prompt == (try? selection.prompt(input, instruction: requirements)) else {
            status = "预览已过期或内容已更改，请重新确认。"
            return
        }
        answer = ""
        run {
            let result = try await GPTDelivery.shared.deliver(item.prompt, to: item.route)
            try Task.checkCancellation()
            self.answer = result
            self.status = "已收到文本 · " + item.route.title
        }
    }

    func cancel() {
        guard canClose else { return }
        operation = nil
        task?.cancel()
        task = nil
        working = false
        status = "已停止等待。已发出的请求可能仍在处理。"
    }

    func reset() {
        guard canClose else { return }
        cancel()
        input = ""
        requirements = ""
        answer = ""
        status = ""
        review = nil
        secret = ""
    }
    func copyAnswer() {
        guard !answer.isEmpty else { return }
        let board = NSPasteboard.general
        board.clearContents()
        status = board.setString(answer, forType: .string) ? "已复制结果，可以粘贴回原文。" : "复制失败。"
    }
    var canCancel: Bool { canClose && working }
}

private struct GPTWorkspaceView: View {
    @ObservedObject var work: GPTWorkspace
    @State private var unlink = false
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Image(systemName: "text.bubble.fill").font(.title).foregroundStyle(Color.accentColor)
                VStack(alignment: .leading, spacing: 3) {
                    Text("提问与写作").font(.title2.bold())
                    Text("使用 Siri 动作或右键服务。系统自带的创作提供方保持原样。")
                        .font(.callout).foregroundStyle(.secondary)
                }
            }
            GroupBox {
                VStack(alignment: .leading, spacing: 10) {
                    if let route = work.route {
                        HStack {
                            Label(route.title, systemImage: "link").font(.headline)
                            Spacer()
                            Button("断开连接…") { unlink = true }
                                .confirmationDialog("断开后清空草稿和回答。如使用 API，还会删除本应用的密钥。", isPresented: $unlink, titleVisibility: .visible) {
                                    Button("断开连接", role: .destructive) { work.unlink() }
                                    Button("取消", role: .cancel) {}
                                }
                        }
                        Text(route.warning).font(.callout).foregroundStyle(.secondary)
                        Text("Siri 口令：Ask Harvey Siri Lab。也可以在快捷指令中搜索 Ask Harvey GPT。")
                            .font(.callout).textSelection(.enabled)
                    } else {
                        Picker("选择连接方式", selection: $work.useAPI) {
                            Text("ChatGPT 快捷指令").tag(false)
                            Text("OpenAI API").tag(true)
                        }.pickerStyle(.segmented).labelsHidden()
                        .onChange(of: work.useAPI) { work.secret = "" }
                        if work.useAPI {
                            Text("api.openai.com · gpt-5.4-mini · API 单独计费，ChatGPT 订阅不含 API 额度。")
                                .font(.callout)
                            HStack {
                                SecureField("本机 OpenAI API 密钥", text: $work.secret)
                                Button("保存到钥匙串") { work.connect() }.disabled(work.secret.isEmpty)
                            }
                        } else {
                            Text("在「快捷指令」中创建 Harvey ChatGPT。用 ChatGPT App 的 Ask ChatGPT 接收快捷指令输入并返回文本。若找不到此动作，可选上方 API。")
                                .font(.callout).textSelection(.enabled)
                            HStack {
                                Button("打开快捷指令") {
                                    NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Shortcuts.app"))
                                }
                                Button("绑定 Harvey ChatGPT") { work.connect() }.buttonStyle(.borderedProminent)
                                Spacer()
                                Link("设置指南", destination: URL(string: "https://github.com/haiwei971-ui/harvey-mac-ai/blob/experimental/siri-lab/Lab/CONNECT.md")!)
                            }
                            Text("仅绑定自己审核过的指令。绑定会在本机查找指令名称，不运行任何动作。")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }.fixedSize(horizontal: false, vertical: true).padding(7)
            }.disabled(work.working)
            Picker("任务", selection: $work.selection) {
                ForEach(GPTTask.allCases, id: \.self) { action in Text(action.rawValue).tag(action) }
            }.pickerStyle(.segmented).labelsHidden().disabled(work.working)
            if work.selection != .ask {
                TextField("补充要求（可选）", text: $work.requirements).disabled(work.working)
            }
            TextEditor(text: $work.input)
                .font(.body).padding(6).scrollContentBackground(.hidden)
                .frame(minHeight: 64).background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 8))
                .disabled(work.working).accessibilityIdentifier("gpt-input")
            HStack {
                if work.working { ProgressView().controlSize(.small) }
                Text(work.status.isEmpty ? "输入问题或原文，发送前可预览。" : work.status)
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                Spacer()
                if work.canCancel { Button("取消") { work.cancel() } }
                else {
                    Button("清空") { work.reset() }.disabled(work.working)
                    Button("预览发送…") { work.prepare() }.buttonStyle(.borderedProminent)
                        .accessibilityIdentifier("gpt-review")
                        .disabled(work.route == nil || work.input.isEmpty || work.working)
                }
            }
            if !work.answer.isEmpty {
                Divider()
                ScrollView {
                    Text(work.answer).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
                }.frame(minHeight: 80)
                HStack {
                    Text("请核对后粘贴，原文未被替换。").font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    Button("复制结果") { work.copyAnswer() }
                }
            }
        }
        .padding(22).frame(minWidth: 550, minHeight: 565)
        .sheet(item: $work.review) { item in
            VStack(alignment: .leading, spacing: 14) {
                Text(item.route.title).font(.headline)
                Text(item.route.warning)
                ScrollView { Text(item.prompt).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading) }
                    .frame(height: 150)
                HStack {
                    Spacer()
                    Button("取消") { work.review = nil }.keyboardShortcut(.cancelAction)
                    Button("仅发送本次") { work.confirm(item) }.buttonStyle(.borderedProminent)
                }
            }.padding(22).frame(width: 470)
        }
    }
}
