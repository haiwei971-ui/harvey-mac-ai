// Confirm that the extracted menu app completes AppKit launch on a disposable CI Mac.
import AppKit
import Foundation

func require(_ value: Bool, _ message: String) {
    if !value {
        FileHandle.standardError.write(Data((message + "\n").utf8))
        exit(1)
    }
}

require(ProcessInfo.processInfo.environment["RUNNER_ENVIRONMENT"] == "github-hosted",
        "Run only on an ephemeral Mac")
require(CommandLine.arguments.count == 2, "Supply the app path")
let bundle = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let process = Process()
process.executableURL = bundle.appendingPathComponent("Contents/MacOS/HarveyMacAI")
try process.run()
let deadline = Date().addingTimeInterval(20)
var launched = false
while Date() < deadline && process.isRunning {
    RunLoop.current.run(until: Date().addingTimeInterval(0.2))
    if let app = NSRunningApplication(processIdentifier: process.processIdentifier),
       app.bundleIdentifier == "io.github.haiwei971-ui.harvey-mac-ai",
       app.isFinishedLaunching && app.activationPolicy == .regular {
        launched = true
        break
    }
}
if process.isRunning { process.terminate() }
require(launched, "Menu app did not finish launching as a regular Dock app")
print("PASS AppKit launch and regular Dock policy for the extracted preview")
