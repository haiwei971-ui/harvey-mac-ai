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

struct LabAppShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: AskHarveyGPT(), phrases: ["Ask \(.applicationName)"],
                    shortTitle: "Ask Harvey GPT", systemImageName: "bubble.left.and.text.bubble.right")
    }
}
