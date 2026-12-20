import Foundation
import AppKit
import AppIntents

private final class MockCompletion: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        precondition(request.url?.absoluteString == "https://api.openai.com/v1/chat/completions")
        let status = Int(request.value(forHTTPHeaderField: "X-Fixture-Status") ?? "200")!
        if status == 0 {
            client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
            return
        }
        let body = status == 200 ? #"{"choices":[{"message":{"content":"fixture response"}}]}"# : "private failure body"
        let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: "HTTP/1.1", headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}

enum GPTChecks {
    @MainActor static func run(_ delegate: LabDelegate) async throws {
        guard GPTRoute.current == nil else { fatalError("Fixture must be unbound") }
        let action = AskHarveyGPT()
        action.question = "fixture only"
        do { _ = try await action.perform(); fatalError("Unbound intent accepted") }
        catch GPTProblem.unbound {}
        print("PASS real AppIntent rejects unbound input before confirmation")
        let writer = WriteWithHarveyGPT()
        for (operation, expected) in [(HarveyWritingTask.draft, GPTTask.draft), (.polish, .polish),
                                      (.summarize, .summary), (.translate, .translate)] {
            writer.operation = operation
            writer.sourceText = "fixture only"
            precondition(writer.operation.task == expected)
            do { _ = try await writer.perform(); fatalError("Unbound writing accepted") }
            catch GPTProblem.unbound {}
        }
        print("PASS writing AppIntent rejects unbound input for all four operations")
        let text = "hello · 你好 🧪\n' $1 `test`"
        let other = UUID(), id = UUID()
        let target = GPTRoute.shortcut(id)
        precondition(GPTRoute(stored: target.stored) == target)
        precondition(GPTRoute(stored: "shortcut.ByName") == nil)
        let row = "Harvey ChatGPT (\(id.uuidString))"
        let parsed = try GPTShortcut.resolve("Other (\(other.uuidString))\n" + row)
        precondition(parsed == id)
        do { _ = try GPTShortcut.resolve("Harvey ChatGPT (copy) (\(id.uuidString))"); fatalError("wrong name accepted") }
        catch GPTProblem.missing {}
        do { _ = try GPTShortcut.resolve(row + "\n" + row); fatalError("duplicate accepted") }
        catch GPTProblem.duplicate {}
        do { _ = try GPTShortcut.arguments(for: id, matching: other); fatalError("changed ID accepted") }
        catch GPTProblem.changed {}
        let args = try GPTShortcut.arguments(for: id, matching: id)
        precondition(args[1] == id.uuidString && !args.contains(text))
        let long = String(repeating: text, count: 900)
        let echo = try await GPTShortcut.invoke([], input: long, seconds: 8, executable: URL(fileURLWithPath: "/bin/cat"))
        precondition(echo == long)
        do { _ = try await GPTShortcut.invoke([], input: "", seconds: 3, executable: URL(fileURLWithPath: "/usr/bin/false")); fatalError("exit ignored") }
        catch GPTProblem.failed {}
        do { _ = try await GPTShortcut.invoke(["3"], input: "", seconds: 1, executable: URL(fileURLWithPath: "/bin/sleep")); fatalError("deadline ignored") }
        catch GPTProblem.timeout {}
        let pending = Task { try await GPTShortcut.invoke(["5"], input: "", seconds: 8, executable: URL(fileURLWithPath: "/bin/sleep")) }
        try await Task.sleep(for: .milliseconds(140))
        pending.cancel()
        do { _ = try await pending.value; fatalError("cancel ignored") } catch is CancellationError {}
        print("PASS shortcut UUID, duplicate and replacement rejection, real pipe round-trip, timeout, cancellation")
        for input in ["", "   ", "\0", String(repeating: "中", count: 11000)] {
            do { _ = try GPTTask.ask.prompt(input); fatalError("invalid text") } catch GPTProblem.badInput {}
        }
        for op in GPTTask.allCases {
            let q = try op.prompt(text, instruction: "请简洁")
            precondition(q.contains(text) && (op == .ask ? q == text : q.contains("请简洁")))
        }
        let secret = "sk-" + UUID().uuidString
        var req = try GPTAPI.request(text, secret: secret)
        let json = try JSONSerialization.jsonObject(with: req.httpBody!) as! [String:Any]
        precondition(json["store"] as? Bool == false && json["model"] as? String == "gpt-5.4-mini")
        precondition(json["messages"] as? [[String:String]] == [["role":"user", "content":text]])
        precondition(req.value(forHTTPHeaderField: "Authorization") == "Bearer " + secret)
        precondition(!String(decoding: req.httpBody!, as: UTF8.self).contains(secret))
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MockCompletion.self]
        let reply = try await GPTAPI.send(req, config: config)
        precondition(reply == "fixture response")
        for status in [0,302,401,429,500] {
            req.setValue(String(status), forHTTPHeaderField: "X-Fixture-Status")
            do { _ = try await GPTAPI.send(req, config: config); fatalError("error accepted") }
            catch let e as GPTProblem { precondition(e == (status == 0 ? .network : .status(status)) && !e.localizedDescription.contains("private")) }
        }
        do { _ = try GPTAPI.parse(Data("{}".utf8)); fatalError("bad JSON accepted") } catch GPTProblem.empty {}
        do { _ = try GPTAPI.parse(Data(count: GPTAPI.limit+1)); fatalError("large response accepted") } catch GPTProblem.tooLarge {}
        print("PASS offline OpenAI request, mock response, 302/401/429/500 handled without fallback")
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let work = delegate.model.workspace
        for op in ["ask","draft","polish","summary"] {
            board.clearContents()
            board.setString(text, forType: .string)
            var problem: NSString?
            delegate.harveyWrite(board, userData: op, error: &problem)
            precondition(problem == nil && work.input == text && !work.working && work.review == nil && work.answer.isEmpty)
            board.clearContents()
            board.setString("do not overwrite", forType: .string)
            delegate.harveyWrite(board, userData: op, error: &problem)
            precondition(problem != nil && work.input == text && board.string(forType: .string) == "do not overwrite")
            work.reset()
        }
        work.input = text
        let review = SendReview(route: target, prompt: text)
        work.confirm(review)
        precondition(!work.working && work.answer.isEmpty)
        let report = delegate.model.state!.report(delegate.model.evidence)
        precondition(!report.contains(text) && !report.contains(secret) && !delegate.model.evidence.confirmed)
        work.reset()
        print("PASS four Services preview only, draft isolation, stale review and diagnostics privacy")
        try await roundTrip(delegate, board, text)
    }

    @MainActor private static func roundTrip(_ delegate: LabDelegate, _ board: NSPasteboard, _ text: String) async throws {
        let work = delegate.model.workspace
        func settle() async throws {
            for _ in 0..<200 {
                if !work.working { return }
                try await Task.sleep(for: .milliseconds(50))
            }
            fatalError("Workspace did not settle")
        }
        let counter = GPTShortcut.command.appendingPathExtension("calls")
        defer { UserDefaults.standard.removeObject(forKey: GPTRoute.preference) }
        work.connect()
        try await settle()
        guard case .shortcut = work.route else { fatalError("Fixture could not bind") }
        board.clearContents()
        board.setString(text, forType: .string)
        var error: NSString?
        delegate.harveyWrite(board, userData: "polish", error: &error)
        precondition(error == nil && work.input == text && work.selection == .polish)
        work.prepare()
        let stale = work.review!
        work.requirements = "keep brief"
        work.confirm(stale)
        precondition(!work.working && work.review == nil && work.answer.isEmpty)
        precondition(!FileManager.default.fileExists(atPath: counter.path))
        work.prepare()
        let current = work.review!
        let expected = try GPTTask.polish.prompt(text, instruction: "keep brief")
        precondition(current.prompt == expected)
        work.confirm(current)
        work.confirm(current)
        try await settle()
        precondition(work.answer == "fixture reply\n" + expected)
        precondition(board.string(forType: .string) == text && !delegate.model.evidence.confirmed)
        work.input = "new draft"
        precondition(work.answer.isEmpty)
        work.unlink()
        precondition(GPTRoute.current == nil && work.route == nil && work.input.isEmpty)
        print("PASS selected text round-trip through a local stand-in, fresh consent, single send, no overwrite")
    }
}
