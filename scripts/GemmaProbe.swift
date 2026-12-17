// Host-only probe of the model adapter. Does not build or launch the macOS app.
import Foundation

@main
enum GemmaProbe {
    static func main() async throws {
        guard ProcessInfo.processInfo.environment["RUNNER_ENVIRONMENT"] == "github-hosted" else { exit(64) }
        let model = try Model(backend: .ollama, name: "gemma3:1b")
        if CommandLine.arguments.last == "--down" {
            do {
                _ = try await Chat.ask(model, prompt: "probe", timeout: 5)
                exit(1)
            } catch HarveyError.network { print("PASS stopped Ollama rejected the probe"); return }
        }
        let check = try await LocalCheck.run(model)
        guard check.hasHan else { throw HarveyError.malformed }
        print("PASS local Gemma 3 returned Han characters")
        let selection = try Selection(text: "The library opens at 9 AM.", operation: .translate,
                                      language: .chinese)
        let result = try await Chat.process(selection, with: model)
        guard result.unicodeScalars.contains(where: { (0x4E00...0x9FFF).contains($0.value) })
            else { throw HarveyError.malformed }
        print("PASS English selection produced Chinese text via Gemma 3")
        var session = Conversation()
        session.reset(enabled: true)
        for prompt in ["请记住代号是蓝鲸。", "刚才的代号是什么？"] {
            let turn = try session.begin(prompt, for: model)
            let reply = try await Chat.answer(turn)
            guard session.finish(turn, answer: reply) else { throw HarveyError.malformed }
        }
        guard session.count == 2 else { throw HarveyError.malformed }
        print("PASS two consecutive replies from Gemma 3 through the conversation adapter")
    }
}
