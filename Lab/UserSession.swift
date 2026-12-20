import Foundation
import Darwin

enum UserSession {
    static func command(for uid: uid_t) -> (executable: URL, arguments: [String])? {
        guard uid != 0 else { return nil }
        return (URL(fileURLWithPath: "/bin/launchctl"),
                ["kickstart", "-k", "gui/\(uid)/com.apple.generativeexperiencesd"])
    }
    // Share one cooldown between the trial and the lab. Store only the time of
    // an attempt, never the settings, prompts, answers, region, or account.
    static let stamp = "HarveySessionAttemptV1"
    static func reserve(_ prefs: UserDefaults, at now: Date) -> Bool {
        if let previous = prefs.object(forKey: stamp) {
            guard let last = previous as? Date, now.timeIntervalSince(last) >= 300 else { return false }
        }
        prefs.set(now, forKey: stamp)
        return prefs.synchronize() && prefs.object(forKey: stamp) as? Date == now
    }

    // launchd acknowledges the request before the provider preferences settle.
    // Re-read only. Never submit a second restart or trust a transient missing flag.
    static func settled(from original: Snapshot, read: () -> Snapshot,
                        pause: () -> Void = { Thread.sleep(forTimeInterval: 0.8) }) -> Snapshot {
        var last: Snapshot?
        for _ in 0..<6 {
            pause()
            let current = read()
            if current == last, current.partner.chatGPT == .notBlocked,
               current.partner.selection == .chatGPT, !current.partner.restricted,
               !original.sessionMismatch || current.sessionRegion == .other { return current }
            last = current
        }
        var final = last ?? original
        if final.partner.chatGPT == .notBlocked && original.partner.chatGPT == .blocked {
            // A single new value at the deadline is not a confirmed transition.
            final.partner.chatGPT = .noFlag
        }
        return final
    }

    #if !LAB_TEST && !HARVEY_UI_FIXTURE
    static func request() -> Notice {
        guard getuid() != 0, getuid() == geteuid(),
              let prefs = UserDefaults(suiteName: "io.github.haiwei971-ui.harvey-siri-lab"),
              reserve(prefs, at: Date()) else {
            return Notice(.warning, "五分钟内已请求过刷新，或无法记录请求时间。本次未执行。")
        }
        return reloadUserService()
    }
    // Ask launchd to reload one user agent. Never retry, elevate, edit
    // preferences or fall back to signalling processes by name.
    private static func reloadUserService() -> Notice {
        let uid = getuid()
        let rejected = Notice(.failure, "系统未接受本次用户服务刷新。请保留现有配置，勿重复尝试或提升权限。")
        guard uid == geteuid(), let command = Self.command(for: uid) else { return rejected }
        let task = Process()
        task.executableURL = command.executable
        task.arguments = command.arguments
        task.environment = ["PATH": "/usr/bin:/bin"]
        task.standardInput = FileHandle.nullDevice
        task.standardOutput = FileHandle.nullDevice
        task.standardError = FileHandle.nullDevice
        let finished = DispatchSemaphore(value: 0)
        task.terminationHandler = { _ in finished.signal() }
        do { try task.run() } catch { return rejected }
        guard finished.wait(timeout: .now() + 8) == .success else {
            if task.isRunning { task.terminate() }
            return Notice(.warning, "等待刷新超时。结果未知，请稍后重新检测，不要重复执行。")
        }
        guard task.terminationReason == .exit, task.terminationStatus == 0 else { return rejected }
        return Notice(.info, "已提交用户服务刷新请求。")
    }
    #endif
}
