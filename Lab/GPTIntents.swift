import AppIntents
import Foundation

struct AskHarveyGPT: AppIntent {
    static var title: LocalizedStringResource = "Ask Harvey GPT"
    static var description = IntentDescription("Send one question to the destination you connected in Harvey Siri Lab.")
    static var authenticationPolicy: IntentAuthenticationPolicy { .requiresLocalDeviceAuthentication }
    static var supportedModes: IntentModes { .background }
    @Parameter(title: "Question", requestValueDialog: "What would you like to ask?")
    var question: String
    static var parameterSummary: some ParameterSummary {
        Summary("Ask \(\.$question)")
    }

    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let text = try GPTTask.ask.prompt(question)
        guard let route = GPTRoute.current else { throw GPTProblem.unbound }
        try Task.checkCancellation()
        switch route {
        case .shortcut:
            try await requestConfirmation(dialog: "Send this question to the linked Harvey ChatGPT shortcut? Its actions may share text.")
        case .api:
            try await requestConfirmation(dialog: "Send this question to OpenAI API (gpt-5.4-mini)? API charges may apply.")
        }
        try Task.checkCancellation()
        let answer = try await GPTDelivery.shared.deliver(text, to: route)
        return .result(value: answer, dialog: "\(answer)")
    }
}

enum HarveyWritingTask: String, AppEnum {
    case draft, polish, summarize, translate
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Writing task"
    static var caseDisplayRepresentations: [Self: DisplayRepresentation] = [
        .draft: "Compose", .polish: "Polish", .summarize: "Summarize", .translate: "Translate"
    ]
    var task: GPTTask {
        switch self {
        case .draft: .draft
        case .polish: .polish
        case .summarize: .summary
        case .translate: .translate
        }
    }
}

struct WriteWithHarveyGPT: AppIntent {
    static var title: LocalizedStringResource = "Write with Harvey GPT"
    static var description = IntentDescription("Compose, polish, summarize or translate text with your linked destination.")
    static var authenticationPolicy: IntentAuthenticationPolicy { .requiresLocalDeviceAuthentication }
    static var supportedModes: IntentModes { .background }
    @Parameter(title: "Writing task", default: .draft)
    var operation: HarveyWritingTask
    @Parameter(title: "Source text", requestValueDialog: "What text should I work on?")
    var sourceText: String
    static var parameterSummary: some ParameterSummary {
        Summary("\(\.$operation) \(\.$sourceText)")
    }

    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let text = try operation.task.prompt(sourceText)
        guard let route = GPTRoute.current else { throw GPTProblem.unbound }
        try Task.checkCancellation()
        switch route {
        case .shortcut:
            try await requestConfirmation(dialog: "Send this text to the linked Harvey ChatGPT shortcut for writing? Its actions may share text.")
        case .api:
            try await requestConfirmation(dialog: "Send this text to OpenAI API (gpt-5.4-mini) for writing? API charges may apply.")
        }
        try Task.checkCancellation()
        let answer = try await GPTDelivery.shared.deliver(text, to: route)
        return .result(value: answer, dialog: "\(answer)")
    }
}

struct LabAppShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: AskHarveyGPT(), phrases: ["Ask \(.applicationName)"],
                    shortTitle: "Ask Harvey GPT", systemImageName: "bubble.left.and.text.bubble.right")
        AppShortcut(intent: WriteWithHarveyGPT(), phrases: ["Write with \(.applicationName)"],
                    shortTitle: "Write with Harvey GPT", systemImageName: "square.and.pencil")
    }
}
