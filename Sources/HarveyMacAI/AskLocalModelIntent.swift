import AppIntents
import Foundation
import HarveyCore

struct AskLocalModelIntent: AppIntent {
    static var title: LocalizedStringResource = "Ask Local Model"
    static var description = IntentDescription("Send one question to the local model selected for Siri in Harvey Mac AI.")
    static var supportedModes: IntentModes { .background }

    @Parameter(title: "Question", requestValueDialog: "What would you like to ask?")
    var question: String

    static var parameterSummary: some ParameterSummary {
        Summary("Ask \(\.$question)")
    }

    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        do {
            try Task.checkCancellation()
            let saved = UserDefaults.standard.string(forKey: ShortcutTarget.key) ?? ""
            let target = try ShortcutTarget(saved: saved)
            let answer = try await target.ask(question)
            return .result(value: answer, dialog: "\(answer)")
        } catch {
            if Task.isCancelled || error is CancellationError { throw CancellationError() }
            throw ShortcutFailure(message: explain(error))
        }
    }
}

struct ShortcutFailure: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

struct HarveyShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: AskLocalModelIntent(),
                    phrases: ["Ask \(.applicationName)"],
                    shortTitle: "Ask Local Model",
                    systemImageName: "bubble.left.and.text.bubble.right")
    }
}
