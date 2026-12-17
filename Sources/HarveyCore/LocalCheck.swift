import Foundation

/// A diagnostic report with no free-form fields from the user, model or server.
public struct LocalCheck: Sendable {
    public static let prompt = "请用中文回答：苹果和香蕉都属于哪类食物？只用两个汉字回答。"
    public let backend: Backend
    public let milliseconds: Int
    public let hasHan: Bool

    init(backend: Backend, answer: String, milliseconds: Int) {
        self.backend = backend
        self.milliseconds = milliseconds
        self.hasHan = answer.unicodeScalars.contains {
            (0x3400...0x4DBF).contains($0.value) || (0x4E00...0x9FFF).contains($0.value)
        }
    }

    public static func run(_ model: Model) async throws -> LocalCheck {
        guard model.backend.localBase != nil else { throw HarveyError.badEndpoint }
        let start = DispatchTime.now().uptimeNanoseconds
        let reply = try await Chat.ask(model, prompt: prompt)
        let elapsed = (DispatchTime.now().uptimeNanoseconds - start) / 1_000_000
        return LocalCheck(backend: model.backend, answer: reply, milliseconds: Int(elapsed))
    }

    public var report: String {
        let v = ProcessInfo.processInfo.operatingSystemVersion
        #if arch(arm64)
        let architecture = "arm64"
        #elseif arch(x86_64)
        let architecture = "x86_64"
        #else
        let architecture = "other"
        #endif
        let language = Locale.preferredLanguages.first?.hasPrefix("zh") == true ? "zh" : "en"
        return [
            "Harvey Mac AI · macOS \(v.majorVersion).\(v.minorVersion).\(v.patchVersion)",
            "build=\(architecture) ui=\(language) service=\(backend.rawValue)",
            "text=yes han=\(hasHan ? "yes" : "no") time_ms=\(milliseconds)"
        ].joined(separator: "\n")
    }
}
