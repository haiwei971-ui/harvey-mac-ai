import Foundation
import CryptoKit

enum Components {
    static func verify(_ root: URL) throws {
        let directory = root.appendingPathComponent(BuiltInRegionSpoofRunner.bundledRelativeDir)
        try BuiltInRegionSpoofRunner.verifyBundledFiles(in: directory)
        let helper = root.resolvingSymlinksInPath().appendingPathComponent("Contents/Helpers/MacLocationHelper")
        guard try helper.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey]).isRegularFile == true,
              helper.resolvingSymlinksInPath().path == helper.standardizedFileURL.path,
              let file = FileHandle(forReadingAtPath: helper.path) else { throw BuiltInError("定位组件异常") }
        defer { try? file.close() }
        let bytes = try file.read(upToCount: expectedLocationHelperSize + 1) ?? Data()
        guard bytes.count == expectedLocationHelperSize,
              BuiltInLocationRunner.sha256Hex(of: bytes) == expectedLocationHelperSHA256 else {
            throw BuiltInError("定位组件损坏")
        }
    }

    static func run(_ change: Change, checked: Snapshot, observed: Observation) -> String {
        #if LAB_TEST
        fatalError("No system operations from the test harness")
        #else
        let current = Hardware.read()
        guard current == checked, current.allows(change, observed: observed) else {
            return "系统状态已变化，未执行。请重新检测。"
        }
        do { try verify(Bundle.main.bundleURL) }
        catch { return "组件完整性检查失败，未操作。请从同一次构建重新获取完整应用。" }
        switch change {
        case .install: return regionResult(BuiltInRegionSpoofRunner.run(.install), change)
        case .refresh: return regionResult(BuiltInRegionSpoofRunner.run(.refresh), change)
        case .remove: return regionResult(BuiltInRegionSpoofRunner.run(.uninstall), change)
        case .locate:
            return locationResult(BuiltInLocationRunner.apply(preset: .applePark, switchRegionToUS: false))
        case .restore: return locationResult(BuiltInLocationRunner.restore())
        }
        #endif
    }

    static func regionResult(_ result: RegionSpoofOutcome, _ action: Change) -> String {
        switch result {
        case .cancelled: return "已取消授权。请核对最新状态。"
        case .needsPrivacyApproval: return "请打开「隐私与安全性」查看 RegionSpoof 批准提示。核对开发者和风险后手动决定，重启后重新检测。"
        case .needsRecoveryMode: return "启动策略不符合要求，未完成安装。请先阅读恢复说明。"
        case .failed(let message, _):
            return "未完成。请先重新检测，若有残留可在下方还原。\n" + String(message.prefix(220))
        case .succeeded, .needsReboot:
            if action == .remove { return "卸载流程已结束。重启核对区码及文件，再手动恢复启动安全性与 SIP。" }
            if action == .refresh { return "已请求重新计算资格。请在 Siri 设置里复查扩展。" }
            return "请核对「隐私与安全性」中的扩展批准提示并手动重启。回到实验版重新检测，再查看 Siri。"
        }
    }

    static func locationResult(_ result: BuiltInLocationOutcome) -> String {
        switch result {
        case .applied(let text), .restored(let text): return text
        case .partialWarning(let title, let detail): return "部分完成 · " + title + "\n" + detail
        case .cancelled: return "已取消授权。"
        case .failed(let message): return "定位操作未完成。请检查备份并尝试还原。\n" + String(message.prefix(220))
        }
    }
}
