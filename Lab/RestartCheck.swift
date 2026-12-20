// Hosted test only. Synthetic provider snapshots and a private test suite.
// No real account, Settings, service, location or extension actions.
import Foundation

@main
struct RestartChecks {
    static func main() {
        let suite = "org.example.harvey-restart-" + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let before = UUID(), after = UUID()
        let empty = RestartReview(defaults: defaults)
        precondition(empty.boot(before) == .none && !empty.hasRecord)
        var blocked = Snapshot()
        blocked.version = .init(majorVersion: 27, minorVersion: 3, patchVersion: 0)
        blocked.region = .mainland
        blocked.eligibility.policy = .mainland
        blocked.sessionRegion = .mainland
        blocked.partner = Partner(selection: .chatGPT, enabled: true, chatGPT: .blocked, qwen: .notBlocked)
        var fresh = blocked
        fresh.eligibility.policy = .other
        fresh.sessionRegion = .other
        fresh.partner.chatGPT = .notBlocked
        let deviceBoot = RestartReview.currentBoot()
        if let deviceBoot {
            precondition(deviceBoot == RestartReview.currentBoot())
            print("PASS current boot token stable on host")
        } else {
            print("SKIP boot token unavailable on host, comparing records without assuming a restart")
        }
        defaults.set("untouched", forKey: "originalPreference")
        precondition(RestartReview.save(blocked, boot: before, defaults: defaults))
        let reopened = RestartReview(defaults: UserDefaults(suiteName: suite)!)
        precondition(reopened.boot(before) == .same && reopened.boot(after) == .changed)
        precondition(reopened.boot(nil) == .unknown && reopened.previous == ProviderRecord(blocked))
        precondition(reopened.summary(fresh, boot: after).contains("标记已解除"))
        precondition(!reopened.summary(blocked, boot: after).contains("标记已解除"))
        precondition(!reopened.report(fresh, boot: after, evidence: Acceptance()).contains("手动通过"))
        precondition(!fresh.canOpenSetup(.unchecked) && fresh.canOpenSetup(.available))
        precondition(!blocked.canOpenSetup(.available))
        var qwen = Acceptance()
        qwen.observed = .qwen
        qwen.composer = .qwen
        precondition(ChoiceReview(blocked, qwen) == nil && ChoiceReview(fresh, qwen) == nil)
        var count = 0
        for entry in [Partner.Entry.noList, .badList, .noEntry, .badEntry, .noFlag, .badFlag, .blocked, .notBlocked] {
            var s = fresh
            s.partner.chatGPT = entry
            precondition(reopened.summary(s, boot: after).contains("标记已解除") == (entry == .notBlocked))
            for restricted in [true, false] {
                s.partner.access.writing = restricted ? .denied : .allowed
                for siri in Observation.allCases {
                    for composer in ComposeProvider.allCases {
                        for a in [true, false] {
                            for b in [true, false] {
                                var check = Acceptance()
                                check.observed = siri
                                check.composer = composer
                                check.siri = a
                                check.writing = b
                                let report = reopened.report(s, boot: after, evidence: check)
                                let valid = siri == .enabled && composer == .chatGPT && a && b &&
                                    entry != .blocked && !restricted
                                precondition(report.contains("手动通过") == valid)
                                precondition(!report.contains(before.uuidString) && !report.contains(after.uuidString))
                                precondition(!report.contains("com.apple.") && !report.contains("/private/"))
                                let classic = siri == .enabled && composer == .writeWithSiri &&
                                    entry == .notBlocked && !restricted
                                precondition(s.canReviewClassic(check) == classic)
                                count += 1
                            }
                        }
                    }
                }
            }
        }
        precondition(count == 2304)
        var stable = NativeSamples()
        stable.accept(fresh, baseline: fresh)
        precondition(!stable.complete && !stable.changed)
        stable.accept(fresh, baseline: fresh)
        precondition(stable.stable && stable.complete && !stable.changed)
        var transient = NativeSamples()
        for s in [fresh, blocked, fresh, fresh] { transient.accept(s, baseline: fresh) }
        precondition(transient.stable && transient.changed && transient.count == 4)
        var unstable = NativeSamples()
        for s in [fresh, blocked, fresh, blocked, fresh, fresh] { unstable.accept(s, baseline: nil) }
        precondition(unstable.complete && !unstable.stable && unstable.count == 5 && unstable.changed)
        precondition(RestartReview.save(fresh, boot: nil, defaults: defaults))
        precondition(RestartReview(defaults: defaults).boot(after) == .unknown)
        var old = fresh
        old.version = .init(majorVersion: 27, minorVersion: 2, patchVersion: 9)
        precondition(!RestartReview.save(old, boot: before, defaults: defaults))
        for corrupt in ["broken" as Any, Data(repeating: 0, count: 1025), Data("{}".utf8)] {
            defaults.set(corrupt, forKey: "HarveyNativeReviewV1")
            let invalid = RestartReview(defaults: defaults)
            precondition(invalid.invalid && invalid.previous == nil && invalid.boot(before) == .unknown)
            precondition(RestartReview.forget(defaults: defaults))
        }
        precondition(defaults.string(forKey: "originalPreference") == "untouched")
        precondition(!RestartReview(defaults: defaults).hasRecord)
        print("PASS 2304 restart report cases, changed/unknown boot, mixed observations, no leaked tokens or inherited approvals")
    }
}
