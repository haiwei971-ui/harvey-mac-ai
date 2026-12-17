// Built only for CI. Each phase runs as a new process with temporary fixture accounts.
import Foundation

@main
enum KeychainCheck {
    enum Failed: Error { case invalidArguments, badValue, unexpectedItem }

    static func checkAbsent(_ base: URL) throws {
        do {
            _ = try Keychain.read(for: base)
            throw Failed.unexpectedItem
        } catch Keychain.Problem.missing {
            return
        }
    }

    static func main() throws {
        let args = CommandLine.arguments
        guard ProcessInfo.processInfo.environment["RUNNER_ENVIRONMENT"] == "github-hosted",
              args.count == 3, let token = UUID(uuidString: args[1]),
              let root = URL(string: "https://\(token.uuidString.lowercased()).invalid") else {
            throw Failed.invalidArguments
        }
        let a = root.appendingPathComponent("first/v1")
        let b = root.appendingPathComponent("second/v1")
        let binding = Keychain.apiBinding
        let model = try Model(backend: .remote, name: "fixture", remoteBase: a.absoluteString)
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(token.uuidString + ".fixture")
        switch args[2] {
        case "write":
            try checkAbsent(a)
            try checkAbsent(b)
            try Keychain.save("fixture-a", for: a)
            try checkAbsent(b)
            try Keychain.save("fixture-b", for: b)
            try checkAbsent(binding)
            let target = try APIShortcut(model: model)
            try Keychain.save(target.encode(), for: binding)
            try target.fingerprint.write(to: file, atomically: true, encoding: .utf8)
        case "replace":
            guard try Keychain.read(for: a) == "fixture-a",
                  try Keychain.read(for: b) == "fixture-b" else { throw Failed.badValue }
            let entry = try Keychain.read(for: binding)
            let id = try String(contentsOf: file, encoding: .utf8)
            let resolved = try APIShortcut.resolve(saved: entry, label: a.absoluteString + "\nfixture", fingerprint: id)
            guard resolved == model, try Keychain.read(for: resolved.base) == "fixture-a" else { throw Failed.badValue }
            try Keychain.save(APIShortcut(model: model).encode(), for: binding)
            try Keychain.save("fixture-replaced", for: a)
        case "delete":
            guard try Keychain.read(for: a) == "fixture-replaced",
                  try Keychain.read(for: b) == "fixture-b" else { throw Failed.badValue }
            let entry = try Keychain.read(for: binding)
            let id = try String(contentsOf: file, encoding: .utf8)
            do {
                _ = try APIShortcut.resolve(saved: entry, label: a.absoluteString + "\nfixture", fingerprint: id)
                throw Failed.unexpectedItem
            } catch APIShortcut.Failure.inactive {
                print("PASS Keychain API command resolved across processes and rejected after rebind")
            }
            try Keychain.remove(for: binding)
            try Keychain.remove(for: a)
            try checkAbsent(a)
            guard try Keychain.read(for: b) == "fixture-b" else { throw Failed.badValue }
            try Keychain.remove(for: b)
        case "confirm":
            try checkAbsent(binding)
            try checkAbsent(a)
            try checkAbsent(b)
        case "cleanup":
            try? FileManager.default.removeItem(at: file)
            try Keychain.remove(for: binding)
            try Keychain.remove(for: a)
            try Keychain.remove(for: b)
        default:
            throw Failed.invalidArguments
        }
        print("PASS Keychain " + args[2])
    }
}
