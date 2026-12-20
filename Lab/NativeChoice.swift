import Foundation

// The independent app has a closed set of operations. Never pass an arbitrary
// Change from the UI to an adapter. In particular this cannot edit eligibility.
enum NativeChoice: CaseIterable {
    case preferChatGPT, restore, forgetReceipt

    var action: Change {
        switch self {
        case .preferChatGPT: return .chooseChatGPT
        case .restore: return .restorePartner
        case .forgetReceipt: return .clearPartnerBackup
        }
    }

    static func offer(_ state: Snapshot, _ evidence: Acceptance) -> Self? {
        guard state.supported else { return nil }
        let p = state.partner
        // Recovery remains possible after a change of eligibility. Never overwrite
        // a new provider, activate an extension or restore while it is in use.
        if p.backup == .qwen {
            if p.selection == .qwen { return .forgetReceipt }
            return p.canRestore && !p.access.stop ? .restore : nil
        }
        // Only reconcile a stale choice when both provider records explicitly
        // allow selection. CH/A by itself is neither permission nor a denial.
        guard state.canReviewSettings, p.canChoose, p.qwen == .notBlocked,
              state.eligibility.readable, !state.eligibility.denied,
              state.eligibility.policy == .other, state.sessionRegion == .other,
              evidence.observed == .qwen, evidence.composer == .qwen else { return nil }
        return .preferChatGPT
    }
}

// A short-lived, single-use review. A fresh system snapshot is checked before
// backup and again before selection. A receipt is retained on uncertain writes.
final class ChoiceReview: Identifiable {
    let id = UUID()
    let choice: NativeChoice
    let snapshot: Snapshot
    let evidence: Acceptance
    let deadline: ContinuousClock.Instant
    private let lock = NSLock()
    private var consumed = false

    init?(_ snapshot: Snapshot, _ evidence: Acceptance, now: ContinuousClock.Instant = .now) {
        guard let choice = NativeChoice.offer(snapshot, evidence) else { return nil }
        self.choice = choice
        self.snapshot = snapshot
        self.evidence = evidence
        deadline = now.advanced(by: .seconds(120))
    }

    func apply(confirmed: Bool, currentEvidence: Acceptance, store: PartnerStore,
               read: () -> Snapshot, settingsRunning: () -> Bool,
               now: () -> ContinuousClock.Instant = { .now }) -> Notice {
        let once = lock.withLock {
            guard !consumed else { return false }
            consumed = true
            return true
        }
        guard once, confirmed, now() < deadline, evidence == currentEvidence else {
            return Notice(.cancelled, "未确认、确认已失效或记录已变化。本次未更改。")
        }
        let current = read()
        guard current == snapshot, NativeChoice.offer(current, currentEvidence) == choice else {
            return Notice(.warning, "系统状态已变化，未执行。请核对当前提供方。")
        }
        guard choice == .forgetReceipt || !settingsRunning() else {
            return Notice(.warning, "请先退出「系统设置」，再重新确认。本次没有写入。")
        }
        return PartnerTransaction.run(choice.action, expected: snapshot.partner, store: store) { expected in
            var staged = snapshot
            staged.partner = expected
            return read() == staged && now() < self.deadline &&
                (self.choice == .forgetReceipt || !settingsRunning())
        }
    }
}
