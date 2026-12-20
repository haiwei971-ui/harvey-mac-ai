// Compiled independently of AppKit, PartnerPreferences and the full lab.
// Tests never touch the host's provider, settings panels, or services.
import Foundation

private final class MemoryChoice: PartnerStore {
    var state: Snapshot
    var events = [String]()
    var afterBackup: ((inout Snapshot) -> Void)?
    var ignoreSelection = false
    var refuseCleanup = false
    init(_ s: Snapshot) { state = s }
    func read() -> Partner { state.partner }
    func saveBackup(_ keep: Bool) -> Bool {
        events.append(keep ? "backup" : "clear")
        if !keep && refuseCleanup { return false }
        state.partner.backup = keep ? .qwen : .none
        if keep { afterBackup?(&state) }
        return true
    }
    func select(_ provider: Partner.Provider) -> Bool {
        events.append(provider.title)
        if !ignoreSelection { state.partner.selection = provider }
        return true
    }
}

@main
struct ChoiceChecks {
    static func main() {
        var base = Snapshot()
        base.version = .init(majorVersion: 27, minorVersion: 3, patchVersion: 0)
        base.region = .mainland
        base.eligibility.readable = true
        base.eligibility.policy = .other
        base.sessionRegion = .other
        base.partner = Partner(selection: .qwen, enabled: false, chatGPT: .notBlocked, qwen: .notBlocked)
        var both = Acceptance()
        both.observed = .qwen
        both.composer = .qwen
        var count = 0
        for policy in [RegionalPolicy.mainland, .other, .regional, .unknown] {
            for cached in [SessionRegion.mainland, .other, .unknown] {
                for mark in [Partner.Entry.blocked, .notBlocked, .noEntry, .badList, .noFlag, .noList, .badFlag, .badEntry] {
                    for observation in Observation.allCases {
                        for composer in ComposeProvider.allCases {
                            var s = base
                            s.eligibility.policy = policy
                            s.sessionRegion = cached
                            s.partner.chatGPT = mark
                            var check = Acceptance()
                            check.observed = observation
                            check.composer = composer
                            let expected = policy == .other && cached == .other && mark == .notBlocked &&
                                observation == .qwen && composer == .qwen
                            precondition((NativeChoice.offer(s, check) == .preferChatGPT) == expected)
                            count += 1
                        }
                    }
                }
            }
        }
        precondition(count == 3456)
        var real = base
        real.eligibility.policy = .mainland
        real.sessionRegion = .mainland
        real.readiness = .ineligible
        real.partner = Partner(selection: .chatGPT, enabled: true, chatGPT: .blocked, qwen: .notBlocked)
        precondition(ChoiceReview(real, both) == nil && !real.canOpenSetup(.available))
        let stop: [(inout Snapshot) -> Void] = [
            { $0.version = .init(majorVersion: 27, minorVersion: 2, patchVersion: 9) },
            { $0.partner.access.managed = true }, { $0.partner.restricted = true },
            { $0.partner.access.writing = .denied }, { $0.partner.access.integrations = .invalid },
            { $0.eligibility.language = .mismatch }, { $0.eligibility.externalBoot = true },
            { $0.eligibility.denied = true }, { $0.eligibility.readable = false },
            { $0.partner.enabled = true }, { $0.partner.enabled = nil },
            { $0.partner.selection = nil }, { $0.partner.qwen = .blocked },
            { $0.partner.backup = .invalid }, { $0.partner.chatGPT = .blocked }
        ]
        for change in stop {
            var state = base
            change(&state)
            precondition(ChoiceReview(state, both) == nil)
        }

        let start = ContinuousClock.now
        let db = MemoryChoice(base)
        func request() -> ChoiceReview { ChoiceReview(db.state, both, now: start)! }
        func perform(_ item: ChoiceReview, confirmed: Bool = true, evidence: Acceptance? = nil,
                     open: Bool = false, seconds: Int = 0) -> Notice {
            item.apply(confirmed: confirmed, currentEvidence: evidence ?? both, store: db,
                       read: { db.state }, settingsRunning: { open }, now: { start.advanced(by: .seconds(seconds)) })
        }
        let cancelled = request()
        precondition(perform(cancelled, confirmed: false).kind == .cancelled)
        precondition(perform(cancelled).kind == .cancelled)
        precondition(perform(request(), open: true).kind == .warning)
        precondition(perform(request(), seconds: 120).kind == .cancelled)
        precondition(perform(request(), evidence: Acceptance()).kind == .cancelled)
        let stale = request()
        db.state = real
        precondition(perform(stale).kind == .warning && db.events.isEmpty)
        db.state = base
        db.afterBackup = { $0.eligibility.policy = .mainland }
        precondition(perform(request()).kind == .warning && db.events == ["backup"])
        precondition(request().choice == .forgetReceipt && perform(request()).kind == .info)
        precondition(db.events == ["backup", "clear"])
        db.state = base
        db.afterBackup = nil
        db.events = []
        let pick = request()
        precondition(perform(pick).kind == .info && db.events == ["backup", "ChatGPT"])
        precondition(perform(pick).kind == .cancelled && db.state.partner.canRestore)
        db.state.partner.chatGPT = .blocked
        db.state.partner.enabled = true
        precondition(ChoiceReview(db.state, both) == nil)
        db.state.partner.enabled = false
        precondition(request().choice == .restore)
        precondition(perform(request()).kind == .info && db.state.partner.backup == .none)
        precondition(db.events == ["backup", "ChatGPT", "千问", "clear"])
        db.state = base
        db.ignoreSelection = true
        precondition(perform(request()).kind == .failure && db.state.partner.backup == .qwen)
        db.refuseCleanup = true
        precondition(perform(request()).kind == .warning && db.state.partner.backup == .qwen)
        print("PASS 3456 standalone native-choice cases, single-use consent, revalidation and rollback")
    }
}
