import Foundation

/// A reproducible, independent non-Qwen baseline. Only for the dedicated check.
/// General use of the app is not limited to this model.
public enum DeviceProbe {
    public static let modelID = "gemma3:1b"
    static let digest = "97558784bdc9175075a72655bf360b15da17df6b3b9e5182af9f8c0c8e58ba7c"

    public enum Failure: Error, Equatable {
        case unsupportedSystem, unconfirmedDevice, modelMismatch, unexpectedReply
    }

    private struct Loaded: Decodable {
        struct Item: Decodable {
            struct Details: Decodable { let family: String? }
            let name: String?
            let model: String?
            let digest: String?
            let details: Details?
        }
        let models: [Item]
    }

    static func verifyModels(_ data: Data) throws {
        guard let models = try? JSONDecoder().decode(Loaded.self, from: data).models,
              models.contains(where: {
                  ($0.name == modelID || $0.model == modelID) &&
                  $0.details?.family == "gemma3" && $0.digest == digest
              }) else { throw Failure.modelMismatch }
    }

    static func eligible(_ system: OperatingSystemVersion, confirmed: Bool) throws {
        guard system.majorVersion > 27 ||
              (system.majorVersion == 27 && system.minorVersion >= 3) else { throw Failure.unsupportedSystem }
        guard confirmed else { throw Failure.unconfirmedDevice }
    }

    static func checkReply(_ reply: String) throws {
        guard reply.contains("水果") else { throw Failure.unexpectedReply }
    }

    static func checkModel() async throws {
        let model = try Model(backend: .ollama, name: modelID)
        let answer = try await Chat.ask(model, prompt: LocalCheck.prompt)
        try checkReply(answer)
        try verifyModels(await Chat.loadedOllamaModels())
        try Task.checkCancellation()
    }

    public static func run(confirmedMainlandPurchase: Bool) async throws -> String {
        let system = ProcessInfo.processInfo.operatingSystemVersion
        try eligible(system, confirmed: confirmedMainlandPurchase)
        try await checkModel()
        return [
            "Harvey Mac AI · macOS \(system.majorVersion).\(system.minorVersion).\(system.patchVersion)",
            "mainland-purchase=operator-confirmed",
            "route=ollama-loopback model=\(modelID) digest=\(digest.prefix(12))",
            "resident-family=gemma3 expected-Chinese-term=yes",
            "siri=untested system-extension=unchanged"
        ].joined(separator: "\n")
    }
}
