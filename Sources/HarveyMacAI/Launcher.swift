import AppKit
import AppIntents
import Foundation
import HarveyCore
import SwiftUI

@main
enum Launcher {
    @MainActor static func main() {
        let args = Array(CommandLine.arguments.dropFirst())
        if args.isEmpty || (args[0].hasPrefix("-") && !args[0].hasPrefix("--")) {
            MenuApp.main()
            return
        }
        guard args == ["--shortcut"] ||
                (args.count == 2 && args[0] == "--ask-api" && args[1].utf8.count == 64) ||
                (args.count == 3 && ["--ask", "--check"].contains(args[0])
                 && Backend(rawValue: args[1])?.localBase != nil) else {
            fail("Usage: HarveyMacAI --shortcut | --ask-api BINDING | --ask|--check ollama|lm-studio MODEL", 64)
        }
        Task.detached {
            do {
                if args[0] == "--check", let backend = Backend(rawValue: args[1]) {
                    let model = try Model(backend: backend, name: args[2])
                    let check = try await LocalCheck.run(model)
                    FileHandle.standardOutput.write(Data((check.report + "\n").utf8))
                    exit(check.hasHan ? 0 : 2)
                }
                var data = Data()
                while data.count <= 65536 {
                    let chunk = FileHandle.standardInput.readData(ofLength: 65537 - data.count)
                    if chunk.isEmpty { break }
                    data.append(chunk)
                }
                guard data.count <= 65536, let prompt = String(data: data, encoding: .utf8) else {
                    throw HarveyError.badPrompt
                }
                let answer: String
                if args[0] == "--ask-api" {
                    let label = UserDefaults.standard.string(forKey: APIShortcut.key) ?? ""
                    guard !label.isEmpty else { throw APIShortcut.Failure.inactive }
                    let saved: String
                    do { saved = try Keychain.read(for: Keychain.apiBinding) }
                    catch Keychain.Problem.missing { throw APIShortcut.Failure.inactive }
                    let model = try APIShortcut.resolve(saved: saved, label: label, fingerprint: args[1])
                    let key = try Keychain.read(for: model.base)
                    answer = try await Chat.ask(model, prompt: prompt, key: key)
                } else if args == ["--shortcut"] {
                    // Exercise the compiled intent directly, without Siri or a Shortcuts workflow.
                    let intent = AskLocalModelIntent()
                    intent.question = prompt
                    guard let value = try await intent.perform().value else { throw HarveyError.malformed }
                    answer = value
                } else {
                    guard let backend = Backend(rawValue: args[1]) else { throw HarveyError.badEndpoint }
                    answer = try await Chat.ask(Model(backend: backend, name: args[2]), prompt: prompt)
                }
                FileHandle.standardOutput.write(Data((answer + "\n").utf8))
                exit(0)
            } catch {
                fail(explain(error), 1)
            }
        }
        dispatchMain()
    }

    private static func fail(_ message: String, _ code: Int32) -> Never {
        FileHandle.standardError.write(Data((message + "\n").utf8))
        exit(code)
    }
}

struct MenuApp: App {
    @NSApplicationDelegateAdaptor(TextService.self) private var services

    init() {
        HarveyShortcuts.updateAppShortcutParameters()
    }

    var body: some Scene {
        // The delegate owns the status item and a regular AppKit window.
        // Retain the SwiftUI app lifecycle and its standard editing commands.
        Settings { EmptyView() }
            .commands { CommandGroup(replacing: .appSettings) {} }
    }
}
