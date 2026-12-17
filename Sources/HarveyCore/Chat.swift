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
        try Task.checkCancellation()
        var request = try model.request(prompt: prompt, key: key)
        request.timeoutInterval = min(request.timeoutInterval, timeout)
        let config = URLSessionConfiguration.ephemeral
        config.httpCookieStorage = nil
        config.httpShouldSetCookies = false
        config.urlCache = nil
        config.urlCredentialStorage = nil
        config.timeoutIntervalForResource = timeout
        if model.backend != .remote { config.connectionProxyDictionary = [:] }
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
            return try decode(data)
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
