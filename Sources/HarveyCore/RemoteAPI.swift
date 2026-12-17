import CryptoKit
import Foundation

public enum DeepSeek: String, CaseIterable, Sendable {
    case flash = "deepseek-flash"
    case pro = "deepseek-v4-pro"

    public static let base = "https://api.deepseek.com"
    public static let preference = "deepseek.model"

    public func model() throws -> Model {
        try Model(backend: .remote, name: rawValue, remoteBase: Self.base)
    }
}

extension Model {
    public var deepSeek: DeepSeek? {
        guard backend == .remote, base.absoluteString == DeepSeek.base else { return nil }
        return DeepSeek(rawValue: name)
    }
}

/// Only fixed fields are shareable. A model name in the request is not proof
/// of which model actually served it. Never relay provider-controlled fields.
public enum RemoteCheck {
    static func request(model: Model, key: String, system: OperatingSystemVersion,
                        confirmed: Bool) throws -> URLRequest {
        try DeviceProbe.eligible(system, confirmed: confirmed)
        guard model.backend == .remote else { throw HarveyError.badEndpoint }
        guard !key.isEmpty else { throw HarveyError.invalidKey }
        return try model.request(prompt: LocalCheck.prompt, key: key)
    }

    static func report(model: Model, system: OperatingSystemVersion, reply: String) throws -> String {
        guard model.backend == .remote else { throw HarveyError.badEndpoint }
        try DeviceProbe.checkReply(reply)
        let route = model.deepSeek.map { "api.deepseek.com requested=\($0.rawValue)" } ?? "custom-https"
        return [
            "Harvey Mac AI · macOS \(system.majorVersion).\(system.minorVersion).\(system.patchVersion)",
            "mainland-purchase=operator-confirmed",
            "route=\(route) expected-Chinese-term=yes",
            "siri=untested system-extension=unchanged"
        ].joined(separator: "\n")
    }

    public static func run(model: Model, key: String, confirmedMainlandPurchase: Bool) async throws -> String {
        let system = ProcessInfo.processInfo.operatingSystemVersion
        let payload = try request(model: model, key: key, system: system, confirmed: confirmedMainlandPurchase)
        let reply = try await Chat.send(payload, local: false)
        try Task.checkCancellation()
        return try report(model: model, system: system, reply: reply)
    }
}

/// A separately enabled API command. Rebinding invalidates old commands even
/// when returning to the same provider. The fingerprint is not a credential.
public struct APIShortcut: Sendable {
    public enum Failure: Error { case inactive }
    public static let key = "shortcut.api.v1"
    public let model: Model
    private let nonce: UUID

    private struct Entry: Codable {
        let base: String
        let name: String
        let nonce: UUID
    }

    public init(model: Model) throws {
        guard model.backend == .remote else { throw Failure.inactive }
        self.model = model
        nonce = UUID()
    }

    public init(saved: String) throws {
        guard saved.utf8.count <= 4096,
              let value = try? JSONDecoder().decode(Entry.self, from: Data(saved.utf8)),
              let validated = try? Model(backend: .remote, name: value.name, remoteBase: value.base)
        else { throw Failure.inactive }
        model = validated
        nonce = value.nonce
    }

    public func encode() throws -> String {
        let value = Entry(base: model.base.absoluteString, name: model.name, nonce: nonce)
        return String(decoding: try JSONEncoder().encode(value), as: UTF8.self)
    }

    /// Preferences carry the label only. The nonce stays in a separate Keychain item.
    public var label: String { model.base.absoluteString + "\n" + model.name }

    var fingerprint: String {
        let data = Data([nonce.uuidString, model.base.absoluteString, model.name].joined(separator: "\n").utf8)
        return SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    public static func resolve(saved: String, label: String, fingerprint: String) throws -> Model {
        let target = try APIShortcut(saved: saved)
        guard target.label == label, target.fingerprint == fingerprint else { throw Failure.inactive }
        return target.model
    }

    public func shellCommand(executable: String) -> String {
        "\(ShortcutTarget.quoted(executable)) --ask-api \(fingerprint)"
    }
}
