import SwiftUI
import HarveyCore

enum Provider: String, CaseIterable {
    case deepSeek, custom, ollama, studio

    var backend: Backend {
        switch self {
        case .deepSeek, .custom: return .remote
        case .ollama: return .ollama
        case .studio: return .studio
        }
    }

    var label: String {
        switch self {
        case .deepSeek: return "DeepSeek"
        case .custom: return ui("Custom API", "自有 API")
        case .ollama: return "Ollama"
        case .studio: return "LM Studio"
        }
    }

    func address(custom: String) -> String {
        if let local = backend.localBase { return local }
        return self == .deepSeek ? DeepSeek.base : custom
    }

    func model(name: String, custom: String) throws -> Model {
        if self == .deepSeek {
            guard let choice = DeepSeek(rawValue: name) else { throw HarveyError.missingModel }
            return try choice.model()
        }
        return try Model(backend: backend, name: name, remoteBase: custom)
    }
}

struct ProviderPicker: View {
    @Binding var provider: Provider

    var body: some View {
        Picker(ui("Provider", "服务"), selection: $provider) {
            ForEach(Provider.allCases, id: \.self) { item in
                Text(item.label).tag(item)
            }
        }.labelsHidden()
    }
}

struct ModelPicker: View {
    let provider: Provider
    @Binding var name: String

    var body: some View {
        if provider == .deepSeek {
            Picker(ui("Model", "模型"), selection: $name) {
                ForEach(DeepSeek.allCases, id: \.self) { choice in
                    Text(verbatim: choice.rawValue).tag(choice.rawValue)
                }
            }
        } else {
            TextField(ui("Model ID", "模型标识"), text: $name).textFieldStyle(.roundedBorder)
        }
    }
}
