// A CI fixture sends one byte only after the local model has received the request.
import Foundation

@main
enum CancelCheck {
    static func main() async throws {
        guard ProcessInfo.processInfo.environment["RUNNER_ENVIRONMENT"] == "github-hosted" else { exit(64) }
        let target = try ShortcutTarget(backend: .studio, name: "cancel-probe")
        let request = Task { try await target.ask("取消测试") }
        let signal = await Task.detached {
            FileHandle.standardInput.readData(ofLength: 1)
        }.value
        guard signal == Data([1]) else { exit(1) }
        request.cancel()
        do {
            _ = try await request.value
            exit(1)
        } catch is CancellationError {
            print("PASS shortcut cancellation during a pending HTTP request")
        }
    }
}
