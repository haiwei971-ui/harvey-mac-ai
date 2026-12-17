import AppKit
import Foundation
import HarveyCore
import SwiftUI

@main
enum Launcher {
    @MainActor static func main() {
        let args = Array(CommandLine.arguments.dropFirst())
        if args.isEmpty || args.first?.hasPrefix("-psn_") == true {
            MenuApp.main()
            return
        }
        // The Shortcuts entry point never reads the menu's provider or Keychain.
        guard args.count == 3, ["--ask", "--check"].contains(args[0]),
              let backend = Backend(rawValue: args[1]), backend.localBase != nil else {
            fail("Usage: HarveyMacAI --ask|--check ollama|lm-studio MODEL", 64)
        }
        let modelName = args[2]
        Task.detached {
            do {
                let model = try Model(backend: backend, name: modelName)
                if args[0] == "--check" {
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
                let answer = try await Chat.ask(model, prompt: prompt)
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
    var body: some Scene {
        MenuBarExtra("Harvey Mac AI", systemImage: "bubble.left.and.text.bubble.right") {
            Panel()
        }
        .menuBarExtraStyle(.window)
    }
}
