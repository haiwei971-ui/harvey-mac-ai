import Foundation
import XCTest
@testable import HarveyCore

/// Session-scoped in-memory fixture. No DNS, socket, API account or global hook.
private final class APIStub: URLProtocol, @unchecked Sendable {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        guard let url = request.url, url.absoluteString == "https://api.deepseek.com/chat/completions",
              request.httpMethod == "POST",
              let auth = request.value(forHTTPHeaderField: "Authorization"),
              auth.hasPrefix("Bearer fixture-"), let status = Int(auth.suffix(3)),
              let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1",
                                             headerFields: ["Content-Type": "application/json"]) else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL))
            return
        }
        let body = status == 200
            ? #"{"choices":[{"message":{"content":"水果","reasoning_content":"internal fixture"}}]}"#
            : #"{"error":{"message":"private upstream diagnostics"}}"#
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
}

final class APITransportTests: XCTestCase {
    private func simulate(_ status: Int) async throws -> String {
        let model = try DeepSeek.flash.model()
        let system = OperatingSystemVersion(majorVersion: 27, minorVersion: 3, patchVersion: 1)
        let request = try RemoteCheck.request(model: model, key: "fixture-\(status)", system: system, confirmed: true)
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [APIStub.self]
        let data = try await Chat.load(request, local: false, timeout: 5, config: config)
        let reply = try Chat.decode(data)
        return try RemoteCheck.report(model: model, system: system, reply: reply)
    }

    func testSimulatedDeepSeekCheck() async throws {
        let report = try await simulate(200)
        XCTAssertTrue(report.contains("expected-Chinese-term=yes"))
        XCTAssertFalse(report.contains("fixture"))
        XCTAssertFalse(report.contains("水果"))
    }

    func testProviderErrorsDoNotExposeDetails() async throws {
        for status in [401, 402, 429, 503] {
            do {
                _ = try await simulate(status)
                XCTFail("Expected HTTP failure")
            } catch {
                XCTAssertEqual(error as? HarveyError, .http(status))
                XCTAssertFalse(String(describing: error).contains("private"))
            }
        }
    }
}
