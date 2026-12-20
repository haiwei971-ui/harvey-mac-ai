import Foundation

private final class MemoryPartner: PartnerStore {
    var state: Partner
    var loseBackup = false
    var failSelect = false
    var ignoreSelect = false
    var refuseCleanup = false
    var enableDuringBackup = false
    var writes = [Partner.Provider]()
    init(_ state: Partner) { self.state = state }
    func read() -> Partner { state }
    func saveBackup(_ keep: Bool) -> Bool {
        if !keep && refuseCleanup { return false }
        if !loseBackup { state.backup = keep ? .qwen : .none }
        if keep && enableDuringBackup { state.enabled = true }
        return true
    }
    func select(_ provider: Partner.Provider) -> Bool {
        writes.append(provider)
        if failSelect { return false }
        if !ignoreSelect { state.selection = provider }
        return true
    }
}

extension Checks {
    @MainActor static func checkPartner(_ base: Snapshot) {
        typealias Device = Partner.Provider
        let qwen = Device.qwen.rawValue
        let chat = Device.chatGPT.rawValue
        let sample: [String: Any] = [
            chat: ["unavailable": false, "enablementCount": 0] as [String: Any],
            qwen: ["unavailable": false]
        ]
        let known = Partner.parse(selection: qwen, settings: sample, enabled: 0, restricted: false, backup: .none)
        precondition(known.canChoose && known.enabled == false)
        let stale: [String: Any] = [
            chat: ["unavailable": true, "enablementCount": 1] as [String: Any],
            qwen: ["unavailable": false, "enablementCount": 0] as [String: Any]
        ]
        let disabled = Partner.parse(selection: chat, settings: stale, enabled: false, restricted: false, backup: .none)
        precondition(!disabled.canChoose && disabled.chatGPTUnavailable == true)
        let diagnostics: [(Any?, Partner.Entry)] = [
            (nil, .noList), ("private-test-value", .badList),
            ([qwen: ["unavailable": false]], .noEntry), ([chat: ["private-test-value"]], .badEntry),
            ([chat: ["enablementCount": 1]], .noFlag), ([chat: ["unavailable": "0"]], .badFlag),
            (stale, .blocked), (sample, .notBlocked)
        ]
        for (settings, expected) in diagnostics {
            let parsed = Partner.parse(selection: "private-test-value", settings: settings, enabled: 0, restricted: false, backup: .none)
            precondition(parsed.chatGPT == expected && parsed.summary.contains("ChatGPT " + expected.rawValue))
            precondition(!parsed.summary.contains("private-test-value") && !parsed.canChoose)
            precondition(parsed.chatGPTUnavailable == nil || [.blocked, .notBlocked].contains(expected))
        }
        print("PASS 8 structured provider states without private preference contents")
        for bad in ["false" as Any, 2, -1, 0.1, 0.0, NSNull(), ["other": false]] {
            precondition(Partner.flag(bad) == nil)
        }
        for settings in [[:], [chat: ["enablementCount": 1]], [chat: ["unavailable": false]],
                         [chat: ["unavailable": "0"], qwen: ["unavailable": false]]] as [[String: Any]] {
            precondition(!Partner.parse(selection: qwen, settings: settings, enabled: false, restricted: false, backup: .none).canChoose)
        }
        var s = base
        var count = 0, allowed = 0
        for selection in [qwen, chat, "other"] {
            for off in [true, false, nil] as [Bool?] {
                for blocked in [true, false, nil] as [Bool?] {
                    for managed in [true, false] {
                        let entry: Partner.Entry = blocked.map { $0 ? .blocked : .notBlocked } ?? .noFlag
                        s.partner = Partner(selection: Device(rawValue: selection), enabled: off,
                                            chatGPT: entry, qwen: .notBlocked, restricted: managed)
                        for observation in Observation.allCases {
                            for composer in ComposeProvider.allCases {
                                let expected = selection == qwen && off == false && blocked == false && !managed &&
                                    observation == .qwen && composer == .qwen
                                let actual = s.allows(.chooseChatGPT, observed: observation, composer: composer)
                                precondition(actual == expected)
                                if actual { allowed += 1 }
                                count += 1
                            }
                        }
                    }
                }
            }
        }
        precondition(count == 1944 && allowed == 1)
        var evidence = Acceptance()
        evidence.observed = .qwen
        evidence.composer = .qwen
        for flag in [true, false, nil] as [Bool?] {
            s.partner = Partner.parse(selection: chat, settings: stale, enabled: flag, restricted: false, backup: .none)
            let report = s.report(evidence)
            let value = flag.map { $0 ? "开" : "关" } ?? "未知"
            precondition(s.next(Acceptance()).contains("偏好已是 ChatGPT"))
            precondition(s.next(evidence).contains("标为不可用") && !report.contains("手动通过"))
            precondition(report.contains("Siri 助手标志 " + value) && report.contains(NativeVerdict.bothQwen.rawValue))
            precondition(report.contains("所选提供方被标为不可用"))
            precondition(Change.allCases.allSatisfy { !s.allows($0, observed: .qwen, composer: .qwen) })
            let store = MemoryPartner(s.partner)
            let blocked = PartnerTransaction.run(.chooseChatGPT, expected: s.partner, store: store)
            precondition(blocked.kind != .info && store.writes.isEmpty && store.state == s.partner)
        }
        let changed = Partner.parse(selection: chat, settings: stale, enabled: true, restricted: false, backup: .none)
        let foreground = LabModel()
        s.partner = Partner.parse(selection: chat, settings: sample, enabled: true, restricted: false, backup: .none)
        precondition(s.partner.selectionConflict == nil)
        foreground.state = s
        foreground.evidence.observed = .enabled
        foreground.evidence.composer = .chatGPT
        foreground.evidence.siri = true
        foreground.evidence.writing = true
        foreground.copied = .report
        foreground.reconcileProvider(s, after: s)
        precondition(foreground.evidence.confirmed && foreground.copied == .report)
        var blockedState = s
        blockedState.partner = changed
        foreground.reconcileProvider(blockedState, after: s)
        precondition(foreground.evidence == Acceptance() && foreground.copied == nil)
        precondition(foreground.state?.partner == changed && foreground.notice?.kind == .warning)
        foreground.reconcileProvider(base, after: s)
        precondition(foreground.state?.partner == changed)
        foreground.notice = nil
        foreground.reconcileProvider(s, after: blockedState)
        precondition(foreground.notice?.text.contains("标记已消失") == true && !foreground.evidence.confirmed)
        s.partner = known
        precondition(!s.offersExperiment(.qwen, composer: .qwen))
        let dialog = LabModel()
        dialog.state = s
        dialog.evidence = evidence
        dialog.propose(.chooseChatGPT)
        let prompt = dialog.proposal!
        dialog.confirm(prompt, consented: false)
        precondition(!dialog.busy)
        dialog.reconcileProvider(blockedState, after: s)
        precondition(dialog.proposal == nil && dialog.state?.partner == changed)
        dialog.confirm(prompt, consented: true)
        precondition(!dialog.busy)
        print("PASS CH/A blocked ChatGPT, independent assistant flag, foreground recheck and stale consent")
        dialog.state = s
        dialog.evidence = evidence
        dialog.propose(.chooseChatGPT)
        let retry = dialog.proposal!
        dialog.state?.partner.enabled = true
        dialog.confirm(retry, consented: true)
        precondition(!dialog.busy && dialog.proposal == nil)
        let db = MemoryPartner(known)
        func act(_ change: Change, _ store: MemoryPartner) -> Notice {
            PartnerTransaction.run(change, expected: store.state, store: store)
        }
        let chosen = act(.chooseChatGPT, db)
        precondition(chosen.kind == .info && db.state.canRestore && db.writes == [.chatGPT])
        precondition(db.state.enabled == false && db.state.chatGPTUnavailable == false)
        precondition(chosen.verified(after: .chooseChatGPT, snapshot: s).kind == .warning)
        s.partner = db.state
        precondition(chosen.verified(after: .chooseChatGPT, snapshot: s).kind == .info)
        precondition(!s.report(evidence).contains("手动通过") && evidence.verdict == .bothQwen)
        precondition(act(.chooseChatGPT, db).kind != .info && db.writes.count == 1)
        let restored = act(.restorePartner, db)
        precondition(restored.kind == .info && db.state == known && db.writes == [.chatGPT, .qwen])
        for failure in 0..<4 {
            let bad = MemoryPartner(known)
            bad.loseBackup = failure == 0
            bad.enableDuringBackup = failure == 1
            bad.ignoreSelect = failure == 2
            bad.failSelect = failure == 3
            precondition(act(.chooseChatGPT, bad).kind != .info)
            precondition(bad.state.selection == .qwen && bad.writes.count == (failure < 2 ? 0 : 1))
            if failure >= 2 {
                precondition(bad.state.backup == .qwen && act(.clearPartnerBackup, bad).kind == .info)
                precondition(bad.state == known && bad.writes.count == 1)
            }
        }
        let conflict = MemoryPartner(s.partner)
        conflict.state.selection = nil
        precondition(act(.restorePartner, conflict).kind != .info && conflict.writes.isEmpty)
        conflict.state = s.partner
        conflict.state.enabled = true
        precondition(act(.restorePartner, conflict).kind != .info && conflict.writes.isEmpty)
        conflict.state = s.partner
        conflict.ignoreSelect = true
        precondition(act(.restorePartner, conflict).kind != .info && conflict.state.backup == .qwen)
        conflict.ignoreSelect = false
        conflict.refuseCleanup = true
        precondition(act(.restorePartner, conflict).kind == .warning && conflict.state.backup == .qwen)
        print("PASS 1944 native selection gates, stale ChatGPT, consent, backup, conflict and rollback")
    }
}
