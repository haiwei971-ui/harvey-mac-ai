import Foundation

public enum Backend: String, CaseIterable, Codable, Sendable {
    case ollama
    case studio = "lm-studio"
    case remote

    public var localBase: String? {
        switch self {
        case .ollama: return "http://127.0.0.1:11434/v1"
        case .studio: return "http://127.0.0.1:1234/v1"
        case .remote: return nil
        }
    }
}

public enum HarveyError: Error, Equatable, Sendable {
    case missingModel, badEndpoint, badPrompt, cloudModel, invalidKey
    case noShortcut, timedOut, network, redirect, malformed, tooLarge, http(Int)
}

public struct Model: Sendable, Equatable {
    public let backend: Backend
    public let name: String
    public let base: URL

    public init(backend: Backend, name: String, remoteBase: String = "") throws {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, name.utf8.count <= 256,
              name.rangeOfCharacter(from: .controlCharacters) == nil else {
            throw HarveyError.missingModel
        }
        self.name = name
        self.backend = backend
        if let local = backend.localBase {
            let lower = name.lowercased()
            // A loopback Ollama endpoint can itself be a cloud relay.
            if backend == .ollama && (lower.contains(":cloud") || lower.hasSuffix("-cloud")) {
                throw HarveyError.cloudModel
            }
            guard let url = URL(string: local) else { throw HarveyError.badEndpoint }
            base = url
        } else {
            base = try Self.remoteURL(remoteBase)
        }
    }

    // Keep credential identity stable. Take a base URL, never a complete method URL.
    public static func remoteURL(_ input: String) throws -> URL {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let allowed = CharacterSet(charactersIn:
            "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~:/")
        guard text.utf8.count <= 512, text.unicodeScalars.allSatisfy({ allowed.contains($0) }),
              var parts = URLComponents(string: text), parts.scheme?.lowercased() == "https",
              let host = parts.host, !host.isEmpty, parts.user == nil, parts.password == nil,
              parts.query == nil, parts.fragment == nil, !host.hasSuffix("."),
              (1...65535).contains(parts.port ?? 443) else { throw HarveyError.badEndpoint }
        parts.scheme = "https"
        parts.host = host.lowercased()
        if parts.port == 443 { parts.port = nil }
        let path = parts.path.split(separator: "/")
        guard !path.contains("."), !path.contains(".."),
              !path.contains(where: { $0.contains(":") }) else { throw HarveyError.badEndpoint }
        parts.path = path.isEmpty ? "" : "/" + path.joined(separator: "/")
        guard !parts.path.lowercased().hasSuffix("/chat/completions"),
              let url = parts.url else { throw HarveyError.badEndpoint }
        return url
    }

    public var endpoint: URL { base.appendingPathComponent("chat/completions") }

    public static let inputLimit = 64 * 1024

    static func validate(_ prompt: String) throws -> String {
        guard prompt.utf8.count <= inputLimit else { throw HarveyError.badPrompt }
        let text = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { throw HarveyError.badPrompt }
        return text
    }

    public func request(prompt: String, key: String? = nil) throws -> URLRequest {
        try build(prompt: prompt, key: key, previous: [])
    }

    func build(prompt: String, key: String?, previous: [[String: String]],
               preserveSpacing: Bool = false) throws -> URLRequest {
        let trimmed = try Self.validate(prompt)
        var request = URLRequest(url: endpoint, cachePolicy: .reloadIgnoringLocalCacheData,
                                 timeoutInterval: 60)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if backend == .remote, let key, !key.isEmpty {
            guard key.utf8.count <= 4096, key.utf8.allSatisfy({ (33...126).contains($0) }) else {
                throw HarveyError.invalidKey
            }
            request.setValue("Bearer " + key, forHTTPHeaderField: "Authorization")
        }
        let current = ["role": "user", "content": preserveSpacing ? prompt : trimmed]
        var payload: [String: Any] = [
            "model": name, "stream": false,
            "messages": previous + [current]
        ]
        // Keep the short-response path predictable. Never send provider-specific
        // options to a compatible third-party gateway.
        if deepSeek != nil { payload["thinking"] = ["type": "disabled"] }
        request.httpBody = try JSONSerialization.data(withJSONObject: payload)
        return request
    }
}
