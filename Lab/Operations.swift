import Foundation
import CryptoKit
import Darwin
import AppKit

enum Components {
    enum Scope { case all, region, location }
    enum Fault: Error { case invalidResource }

    /// Every component must be a bounded, regular file reached without a link.
    /// Check the entire directory, since the vendor stages it as a unit.
    static func verify(_ root: URL, scope: Scope = .all) throws {
        let base = root.resolvingSymlinksInPath()
        let fm = FileManager.default
        func validate(_ relative: String, digest: String, exactSize: Int? = nil) throws {
            let url = base.appendingPathComponent(relative)
            guard url.resolvingSymlinksInPath().path == url.standardizedFileURL.path else { throw Fault.invalidResource }
            let fd = open(url.path, O_RDONLY | O_CLOEXEC | O_NONBLOCK | O_NOFOLLOW)
            guard fd >= 0 else { throw Fault.invalidResource }
            let file = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
            defer { try? file.close() }
            var info = stat()
            let cap = exactSize ?? 2_097_152
            guard fstat(fd, &info) == 0, info.st_mode & S_IFMT == S_IFREG,
                  info.st_nlink == 1, info.st_size > 0, info.st_size <= cap,
                  exactSize == nil || info.st_size == exactSize!,
                  let data = try file.read(upToCount: cap + 1), data.count == info.st_size,
                  BuiltInLocationRunner.sha256Hex(of: data) == digest else { throw Fault.invalidResource }
        }
        if scope != .location {
            let rel = BuiltInRegionSpoofRunner.bundledRelativeDir
            let tree = base.appendingPathComponent(rel)
            var expected = Set(labResourceDigests.keys)
            for path in labResourceDigests.keys {
                var dir = (path as NSString).deletingLastPathComponent
                while !dir.isEmpty {
                    expected.insert(dir)
                    dir = (dir as NSString).deletingLastPathComponent
                }
            }
            guard tree.resolvingSymlinksInPath().path == tree.standardizedFileURL.path,
                  Set(try fm.subpathsOfDirectory(atPath: tree.path)) == expected else { throw Fault.invalidResource }
            for (path, hash) in labResourceDigests { try validate(rel + "/" + path, digest: hash) }
        }
        if scope != .region {
            try validate("Contents/Helpers/MacLocationHelper", digest: expectedLocationHelperSHA256,
                         exactSize: expectedLocationHelperSize)
        }
    }

    static func run(_ change: Change, checked: Snapshot, observed: Observation, composer: ComposeProvider) -> Notice {
        #if LAB_TEST
        fatalError("No system operations from the test harness")
        #else
        let current = Hardware.read()
        guard current == checked, current.allows(change, observed: observed, composer: composer) else {
            return Notice(.warning, "系统或组件状态已改变，本次未执行。请核对新结果。")
        }
        switch change {
        case .chooseChatGPT, .restorePartner, .clearPartnerBackup:
            if change != .clearPartnerBackup,
               !NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.systempreferences").isEmpty {
                return Notice(.warning, "请先按 ⌘Q 退出系统设置，避免同时修改偏好。本次未写入。")
            }
            return PartnerTransaction.run(change, expected: current.partner, store: PartnerPreferences())
        case .reloadSession: return reloadUserService()
        case .install: return regionResult(BuiltInRegionSpoofRunner.run(.install), change)
        case .refresh: return regionResult(BuiltInRegionSpoofRunner.run(.refresh), change)
        case .remove: return regionResult(BuiltInRegionSpoofRunner.run(.uninstall), change)
        case .locate:
            return locationResult(BuiltInLocationRunner.apply(preset: .applePark, switchRegionToUS: false))
        case .restore: return locationResult(BuiltInLocationRunner.restore())
        }
        #endif
    }

    #if !LAB_TEST
    // Ask launchd to reload one user agent. Never retry, elevate, edit
    // preferences or fall back to signalling processes by name.
    private static func reloadUserService() -> Notice {
        let uid = getuid()
        let rejected = Notice(.failure, "系统未接受本次用户服务刷新。请保留现有配置，勿重复尝试或提升权限。")
        guard uid != 0, uid == geteuid() else { return rejected }
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/bin/launchctl")
        task.arguments = ["kickstart", "-k", "gui/\(uid)/com.apple.generativeexperiencesd"]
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

    // Keep raw helper and OS diagnostics out of the UI, pasteboard and support reports.
    static func regionResult(_ result: RegionSpoofOutcome, _ action: Change) -> Notice {
        switch result {
        case .cancelled: return Notice(.cancelled, "已取消授权，请核对最新状态。")
        case .needsPrivacyApproval:
            return Notice(.warning, "请到「隐私与安全性」核对 RegionSpoof 的批准提示。由你决定是否继续。重启后请重新检测。")
        case .needsRecoveryMode: return Notice(.failure, "启动策略不符合要求。请先查看风险与恢复说明。")
        case .failed(let message, _):
            if message.contains("扩展已被更改") || message.contains("不匹配") || message.contains("符号链接") {
                return Notice(.failure, "文件与本版记录不一致，已停止。请保留备份，使用原安装版本核查。")
            }
            if message.contains("资格") {
                return Notice(.warning, "系统未确认 Apple 智能资格。请核对设备语言、账户地区及启动盘。")
            }
            return Notice(.failure, "未能核实「\(action.rawValue)」的结果。请重新检测，保留备份，勿重复安装。")
        case .succeeded, .needsReboot:
            if action == .remove { return Notice(.info, "卸载流程结束。请重启后核对区码和启动项，并手动恢复启动安全性与 SIP。") }
            if action == .refresh { return Notice(.info, "已请求重新计算资格。请到 Siri 设置中复查扩展。") }
            return Notice(.info, "组件已写入。请核对「隐私与安全性」中的批准提示，重启后再检查 Siri。")
        }
    }

    static func locationResult(_ result: BuiltInLocationOutcome) -> Notice {
        switch result {
        case .applied: return Notice(.info, "定位和国家码已写入。请手动重启，复查 Siri 和系统定位。")
        case .restored(let text):
            if text.contains("无需还原") { return Notice(.info, "已检查，未找到待还原的定位或国家码备份。") }
            return Notice(.info, "已核对并还原本版保存的配置，请重启并确认定位。")
        case .partialWarning:
            return Notice(.warning, "部分完成。定位与国家码未能同时确认。请保留备份并检查还原，暂勿卸载或升级。")
        case .cancelled: return Notice(.cancelled, "已取消授权。")
        case .failed: return Notice(.failure, "定位操作未能核实。请保留原始备份，重新检测并检查还原。")
        }
    }
}
