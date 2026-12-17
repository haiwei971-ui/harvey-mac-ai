import AppKit
import SwiftUI
import HarveyCore

struct APICommandRow: View {
    let selected: Model?
    @Binding var saved: String
    @Binding var status: String
    @State private var candidate: Model?
    @State private var confirming = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(ui("API shortcut", "API 快捷指令"))
                Spacer()
                if !saved.isEmpty {
                    Button(ui("Unlink API", "解除 API 绑定")) {
                        do {
                            try Keychain.remove(for: Keychain.apiBinding)
                            saved = ""
                            status = ui("API command disabled.", "API 命令已停用。")
                        } catch { status = explain(error) }
                    }
                }
                Button(ui("Bind & copy", "绑定并复制 API 命令")) {
                    candidate = selected
                    confirming = candidate != nil
                }.disabled(selected == nil)
            }
            if !saved.isEmpty {
                Text(verbatim: saved.replacingOccurrences(of: "\n", with: " · "))
                    .foregroundStyle(.secondary).textSelection(.enabled)
            }
        }
        .font(.caption).controlSize(.small)
        .confirmationDialog(ui("Allow this API command to send questions?", "允许 API 命令直接发送问题？"),
                            isPresented: $confirming, titleVisibility: .visible, presenting: candidate) { model in
            Button(ui("Bind & copy", "绑定并复制")) { bind(model) }
            Button(ui("Cancel", "取消"), role: .cancel) {}
        } message: { model in
            Text(verbatim: "\(model.base.absoluteString)\n\(model.name)\n" +
                 ui("Each run sends stdin using your key and may cost money. This replaces the old API command. Use trusted shortcuts only.",
                    "每次运行会使用你的密钥发送标准输入，可能产生费用。旧 API 命令将失效。请仅用于可信的快捷指令。"))
        }
    }

    private func bind(_ model: Model) {
        guard let path = Bundle.main.executableURL?.path, selected == model else { return }
        do {
            _ = try Keychain.read(for: model.base)
            let target = try APIShortcut(model: model)
            let value = try target.encode()
            let board = NSPasteboard.general
            board.clearContents()
            guard board.setString(target.shellCommand(executable: path), forType: .string) else {
                status = ui("Copy failed.", "复制失败。")
                return
            }
            try Keychain.save(value, for: Keychain.apiBinding)
            saved = target.label
            status = ui("API command copied. Pass input to stdin.", "已复制 API 命令。请将输入传递至标准输入。")
        } catch { status = explain(error) }
    }
}
