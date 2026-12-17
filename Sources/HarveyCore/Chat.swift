import Foundation

private final class NoRedirects: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

public enum Chat {
    private struct Response: Decodable {
        struct Choice: Decodable {
            struct Message: Decodable { let content: String }
            let message: Message
        }
        let choices: [Choice]
    }

    static let maxBytes = 2 * 1024 * 1024

    static func check(status: Int) throws {
        if (300..<400).contains(status) { throw HarveyError.redirect }
        guard (200..<300).contains(status) else { throw HarveyError.http(status) }
    }

    static func decode(_ data: Data) throws -> String {
        guard data.count <= maxBytes else { throw HarveyError.tooLarge }
        guard let response = try? JSONDecoder().decode(Response.self, from: data),
              let answer = response.choices.first?.message.content
                .trimmingCharacters(in: .whitespacesAndNewlines), !answer.isEmpty else {
            throw HarveyError.malformed
        }
        return answer
    }

    public static func ask(_ model: Model, prompt: String, key: String? = nil,
                           timeout: TimeInterval = 90) async throws -> String {
        try await send(model.request(prompt: prompt, key: key),
                       local: model.backend.localBase != nil, timeout: timeout)
    }

    public static func answer(_ turn: ChatTurn, key: String? = nil) async throws -> String {
        try await send(turn.request(key: key), local: turn.isLocal)
    }

    public static func process(_ selection: Selection, with model: Model) async throws -> String {
        try await send(selection.request(for: model), local: true)
    }

    public static func processRemotely(_ selection: Selection, with model: Model, key: String) async throws -> String {
        try await send(selection.remoteRequest(for: model, key: key), local: false)
    }

    static func send(_ payload: URLRequest, local: Bool, timeout: TimeInterval = 90) async throws -> String {
        try decode(await load(payload, local: local, timeout: timeout))
    }

    static func loadedOllamaModels() async throws -> Data {
        guard let url = URL(string: "http://127.0.0.1:11434/api/ps") else { throw HarveyError.badEndpoint }
        return try await load(URLRequest(url: url), local: true, timeout: 5)
    }

    static func load(_ payload: URLRequest, local: Bool, timeout: TimeInterval,
                     config: URLSessionConfiguration = .ephemeral) async throws -> Data {
        try Task.checkCancellation()
        var request = payload
        request.timeoutInterval = min(request.timeoutInterval, timeout)
        config.httpCookieStorage = nil
        config.httpShouldSetCookies = false
        config.urlCache = nil
        config.urlCredentialStorage = nil
        config.timeoutIntervalForResource = timeout
        if local { config.connectionProxyDictionary = [:] }
        let session = URLSession(configuration: config, delegate: NoRedirects(), delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        do {
            let (bytes, response) = try await session.bytes(for: request)
            guard let http = response as? HTTPURLResponse else { throw HarveyError.malformed }
            try check(status: http.statusCode)
            guard response.expectedContentLength <= Int64(maxBytes) else { throw HarveyError.tooLarge }
            var data = Data()
            for try await byte in bytes {
                guard data.count < maxBytes else { throw HarveyError.tooLarge }
                data.append(byte)
            }
            try Task.checkCancellation()
            return data
        } catch let error as HarveyError {
            throw error
        } catch is CancellationError {
            throw CancellationError()
        } catch let error as URLError where error.code == .timedOut {
            try Task.checkCancellation()
            throw HarveyError.timedOut
        } catch {
            try Task.checkCancellation()
            // Never surface raw provider errors, headers, URLs or request bodies.
            throw HarveyError.network
        }
    }
}
