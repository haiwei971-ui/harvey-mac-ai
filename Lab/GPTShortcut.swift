import Foundation
import Darwin

enum GPTShortcut {
    #if LAB_TEST
    // The disposable executable has no path to a user's Shortcuts database.
    static let command = Bundle.main.executableURL!.deletingLastPathComponent().appendingPathComponent("fixture-shortcuts")
    #else
    static let command = URL(fileURLWithPath: "/usr/bin/shortcuts")
    #endif
    static let name = "Harvey ChatGPT"
    static func resolve(_ listing: String) throws -> UUID {
        let matches = listing.split(whereSeparator: \.isNewline).filter { $0.hasPrefix(name + " (") && $0.hasSuffix(")") && $0.count == name.count + 39 }
        guard matches.count <= 1 else { throw GPTProblem.duplicate }
        guard let line = matches.first,
              let id = UUID(uuidString: String(line.dropFirst(name.count + 2).dropLast())) else { throw GPTProblem.missing }
        return id
    }
    static func discover() async throws -> UUID {
        try resolve(try await invoke(["list", "--show-identifiers"], input: "", seconds: 12))
    }
    static func arguments(for id: UUID, matching actual: UUID) throws -> [String] {
        guard id == actual else { throw GPTProblem.changed }
        return ["run", id.uuidString, "--output-type", "public.utf8-plain-text"]
    }

    // No shell, argv prompts, file copies, pasteboard reads or logging. Service
    // callers are never blocked while waiting for Shortcuts to finish.
    static func invoke(_ args: [String], input: String, seconds: Int,
                       executable: URL = command) async throws -> String {
        try Task.checkCancellation()
        let process = Process()
        let incoming = Pipe(), outgoing = Pipe()
        process.executableURL = executable
        process.arguments = args
        process.standardInput = incoming
        process.standardOutput = outgoing
        process.standardError = FileHandle.nullDevice
        let reader = outgoing.fileHandleForReading, writer = incoming.fileHandleForWriting
        let rd = reader.fileDescriptor, wr = writer.fileDescriptor
        guard fcntl(rd, F_SETFL, O_NONBLOCK) != -1, fcntl(wr, F_SETFL, O_NONBLOCK) != -1,
              fcntl(wr, F_SETNOSIGPIPE, 1) != -1 else { throw GPTProblem.failed }
        do { try process.run() } catch { throw GPTProblem.failed }
        var closed = false
        defer {
            if !closed { try? writer.close() }
            try? reader.close()
            if process.isRunning { process.terminate() }
        }
        let end = ContinuousClock.now.advanced(by: .seconds(seconds))
        let payload = Array(input.utf8)
        var offset = 0, output = Data(), eof = false
        var chunk = [UInt8](repeating: 0, count: 16384)
        while true {
            try Task.checkCancellation()
            guard ContinuousClock.now < end else { throw GPTProblem.timeout }
            if offset < payload.count {
                let n = payload.withUnsafeBytes { buf in
                    Darwin.write(wr, buf.baseAddress!.advanced(by: offset), payload.count - offset)
                }
                if n > 0 { offset += n }
                else if n < 0 && errno != EAGAIN && errno != EINTR { throw GPTProblem.failed }
            }
            if !closed && offset == payload.count { try? writer.close(); closed = true }
            let count = chunk.withUnsafeMutableBytes { Darwin.read(rd, $0.baseAddress!, $0.count) }
            if count > 0 {
                guard output.count + count <= GPTAPI.limit else { throw GPTProblem.tooLarge }
                output.append(contentsOf: chunk.prefix(count))
                continue
            }
            if count == 0 { eof = true }
            else if errno != EAGAIN && errno != EINTR { throw GPTProblem.failed }
            if eof && !process.isRunning { break }
            try await Task.sleep(for: .milliseconds(30))
        }
        guard offset == payload.count, process.terminationStatus == 0 else { throw GPTProblem.failed }
        guard let text = String(data: output, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
              !text.isEmpty, !text.utf8.contains(0) else { throw GPTProblem.empty }
        return text
    }
}

actor GPTDelivery {
    static let shared = GPTDelivery()
    private var active = false
    func deliver(_ input: String, to route: GPTRoute) async throws -> String {
        guard !active else { throw GPTProblem.busy }
        active = true
        defer { active = false }
        let prompt = try GPTTask.ask.prompt(input)
        guard GPTRoute.current == route else { throw GPTProblem.changed }
        let result: String
        switch route {
        case .shortcut(let id):
            let args = try GPTShortcut.arguments(for: id, matching: try await GPTShortcut.discover())
            guard GPTRoute.current == route else { throw GPTProblem.changed }
            result = try await GPTShortcut.invoke(args, input: prompt, seconds: 75)
        case .api(let id):
            let secret = try GPTVault.read(id: id)
            guard GPTRoute.current == route else { throw GPTProblem.changed }
            result = try await GPTAPI.send(GPTAPI.request(prompt, secret: secret))
        }
        try Task.checkCancellation()
        guard GPTRoute.current == route else { throw GPTProblem.changed }
        return result
    }
}
