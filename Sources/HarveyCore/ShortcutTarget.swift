import Foundation

/// A separate snapshot. Menu edits never change an existing shortcut's destination.
public struct ShortcutTarget: Sendable {
    public static let key = "shortcut.target"
    public let model: Model

    private struct Selection: Codable {
        let backend: Backend
        let name: String
    }

    public init(backend: Backend, name: String) throws {
        guard backend == .ollama || backend == .studio else { throw HarveyError.noShortcut }
        model = try Model(backend: backend, name: name)
    }

    public init(saved: String) throws {
        guard saved.utf8.count <= 2048,
              let entry = try? JSONDecoder().decode(Selection.self, from: Data(saved.utf8)) else {
            throw HarveyError.noShortcut
        }
        try self.init(backend: entry.backend, name: entry.name)
    }

    public func encode() throws -> String {
        let data = try JSONEncoder().encode(Selection(backend: model.backend, name: model.name))
        return String(decoding: data, as: UTF8.self)
    }

    /// Only the path and a constant option reach the shell. Prompts stay on stdin.
    public static func shellCommand(executable: String) -> String {
        "\(quoted(executable)) --shortcut"
    }

    static func quoted(_ executable: String) -> String {
        let escaped = executable.replacingOccurrences(of: "'", with: "'\\''")
        return "'\(escaped)'"
    }

    public func ask(_ question: String) async throws -> String {
        try Task.checkCancellation()
        let answer = try await Chat.ask(model, prompt: question, timeout: 20)
        try Task.checkCancellation()
        return answer
    }
}
