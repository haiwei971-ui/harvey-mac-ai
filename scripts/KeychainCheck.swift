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
        switch args[2] {
        case "write":
            try checkAbsent(a)
            try checkAbsent(b)
            try Keychain.save("fixture-a", for: a)
            try checkAbsent(b)
            try Keychain.save("fixture-b", for: b)
        case "replace":
            guard try Keychain.read(for: a) == "fixture-a",
                  try Keychain.read(for: b) == "fixture-b" else { throw Failed.badValue }
            try Keychain.save("fixture-replaced", for: a)
        case "delete":
            guard try Keychain.read(for: a) == "fixture-replaced",
                  try Keychain.read(for: b) == "fixture-b" else { throw Failed.badValue }
            try Keychain.remove(for: a)
            try checkAbsent(a)
            guard try Keychain.read(for: b) == "fixture-b" else { throw Failed.badValue }
            try Keychain.remove(for: b)
        case "confirm":
            try checkAbsent(a)
            try checkAbsent(b)
        case "cleanup":
            try Keychain.remove(for: a)
            try Keychain.remove(for: b)
        default:
            throw Failed.invalidArguments
        }
        print("PASS Keychain " + args[2])
    }
}
