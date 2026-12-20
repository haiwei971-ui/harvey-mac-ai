import Foundation
import AppKit

/// A separate host-only executable. The only system mutation entry in this
/// build is a fatal error. It never launches or tests an installed extension.
@main
struct Checks {
    static func checkNativeSetup(_ base: Snapshot) {
        var state = base
        state.partner = Partner(selection: .chatGPT, enabled: true, chatGPT: .blocked, qwen: .notBlocked)
        state.eligibility.policy = .mainland
        state.eligibility.language = .matched
        precondition(state.canReviewSettings && !state.allows(.chooseChatGPT, observed: .qwen, composer: .qwen))
        precondition(NativeSettings.setup.url.absoluteString == "x-apple.systempreferences:com.apple.Siri-Settings.extension?ExternalAIModel&view=setUpChatGPT")
        precondition(NativeSettings.siri.url.query == nil)
        precondition(NativeSettings.allCases.allSatisfy { $0.url.scheme == "x-apple.systempreferences" })
        precondition(state.setupGuidance(.qwen).contains("Not Now"))
        precondition(state.setupGuidance(.pending).contains("不可用"))
        for observation in Observation.allCases {
            precondition(!state.canOpenSetup(observation))
        }
        state.partner.chatGPT = .notBlocked
        precondition(!state.canOpenSetup(.available))
        state.eligibility.policy = .other
        state.sessionRegion = .other
        precondition(Observation.allCases.filter { state.canOpenSetup($0) } == [.available])
        for record in [Partner.Entry.noFlag, .noList, .blocked, .badFlag, .badEntry, .badList, .noEntry] {
            var uncertain = state
            uncertain.partner.chatGPT = record
            precondition(!uncertain.canOpenSetup(.available))
        }
        state.sessionRegion = .mainland
        precondition(!state.canOpenSetup(.available))
        state.sessionRegion = .other
        state.eligibility.language = .mismatch
        precondition(!state.canReviewSettings && !state.canOpenSetup(.available))
        state.eligibility.language = .matched
        state.partner.access.managed = true
        precondition(!state.canOpenSetup(.available))
        state.partner.access.managed = false
        state.partner.access.integrations = .denied
        precondition(!state.canOpenSetup(.available))
        print("PASS native setup URLs, Qwen redirect stop, explicit ChatGPT row and restrictions")
    }

    @MainActor static func checkProviderReload(_ base: Snapshot) {
        precondition(UserSession.command(for: 0) == nil)
        for uid in [uid_t(501), uid_t(502)] {
            let command = UserSession.command(for: uid)!
            precondition(command.executable.path == "/bin/launchctl")
            precondition(command.arguments == ["kickstart", "-k", "gui/\(uid)/com.apple.generativeexperiencesd"])
        }
        print("PASS session command targets one GUI user, rejects root, no service operations executed")
        var conflict = base
        conflict.partner = Partner(selection: .chatGPT, enabled: true, chatGPT: .blocked, qwen: .notBlocked)
        conflict.eligibility.policy = .mainland
        conflict.eligibility.language = .matched
        conflict.eligibility.policyInputs = [.device]
        conflict.sessionRegion = .mainland
        precondition(conflict.reloadReason(.qwen, .qwen) == nil)
        precondition(Change.allCases.filter { conflict.allows($0, observed: .qwen, composer: .qwen) }.isEmpty)
        var total = 0
        for observation in Observation.allCases {
            for composer in ComposeProvider.allCases {
                for ready in [Readiness.ready, .off, .pending, .ineligible, .unknown] {
                    for protection in [Protection.standard, .limited, .unknown, .unsafe] {
                        var s = conflict
                        s.readiness = ready
                        s.protection = protection
                        precondition(!s.allows(.reloadSession, observed: observation, composer: composer))
                        precondition(!s.canOpenSetup(observation))
                        total += 1
                    }
                }
            }
        }
        precondition(total == 720)
        let exclusions: [(inout Snapshot) -> Void] = [
            { $0.partner.restricted = true }, { $0.partner.access.managed = true },
            { $0.partner.access.integrations = .denied }, { $0.partner.access.writing = .denied },
            { $0.partner.backup = .invalid }, { $0.partner.enabled = nil },
            { $0.partner.selection = .qwen }, { $0.partner.chatGPT = .noFlag },
            { $0.partner.qwen = .blocked }, { $0.eligibility.language = .mismatch },
            { $0.eligibility.denied = true }, { $0.eligibility.externalBoot = true },
            { $0.region = .unknown }, { $0.installed = true }, { $0.conflict = true },
            { $0.eligibility.policy = .unknown }, { $0.inventoryUnknown = true }
        ]
        for change in exclusions {
            var state = conflict
            change(&state)
            precondition(!state.allows(.reloadSession, observed: .qwen, composer: .qwen))
        }
        var changed = conflict
        changed.region = .us
        changed.eligibility.policy = .other
        changed.sessionRegion = .other
        changed.partner.chatGPT = .notBlocked
        precondition(changed.reloadReason(.enabled, .qwen) == .changedProvider)
        precondition(changed.reloadReason(.enabled, .chatGPT) == nil)
        let response = Notice(.info, "")
        precondition(response.afterReload(from: conflict, to: conflict).text.contains("仍标为不可用"))
        let failed = Notice(.failure, "denied")
        precondition(failed.afterReload(from: conflict, to: changed) == failed)
        var missing = changed
        missing.partner.chatGPT = .noEntry
        var samples = [missing, changed, conflict, changed, changed]
        let updated = UserSession.settled(from: conflict, read: { samples.removeFirst() }, pause: {})
        precondition(updated == changed && samples.isEmpty)
        precondition(response.afterReload(from: conflict, to: updated).text.contains("尚未验证"))
        precondition(response.afterReload(from: conflict, to: missing).kind == .warning)
        var delayed = [conflict, conflict, conflict, conflict, conflict, changed]
        let late = UserSession.settled(from: conflict, read: { delayed.removeFirst() }, pause: {})
        precondition(response.afterReload(from: conflict, to: late).kind == .warning)
        let suite = "org.example.harvey-check-" + UUID().uuidString
        let prefs = UserDefaults(suiteName: suite)!
        defer { prefs.removePersistentDomain(forName: suite) }
        let now = Date(timeIntervalSince1970: 1800000000)
        precondition(UserSession.reserve(prefs, at: now))
        precondition(!UserSession.reserve(prefs, at: now.addingTimeInterval(299)))
        precondition(!UserSession.reserve(prefs, at: now.addingTimeInterval(-1)))
        precondition(UserSession.reserve(prefs, at: now.addingTimeInterval(300)))
        print("PASS 720 session retry cases, 17 vetoes, eventual readback and persisted cooldown")
    }

    @MainActor static func checkRegionalInputs(_ base: Snapshot) throws {
        let fields = Eligibility.Input.allCases
        func sample(_ devicePolicy: Int, _ models: Int, language: [String: Any] = [:], core: Any? = 4) throws -> Eligibility {
            func domain(_ answer: Int, mask: Int, code: Int) -> [String: Any] {
                var status: [String: Any] = ["UNRELATED": "never-export-this"]
                for (index, input) in fields.enumerated() where (mask & (1 << index)) != 0 {
                    status["OS_ELIGIBILITY_INPUT_" + input.key] = code
                }
                return ["os_eligibility_answer_t": answer, "status": status]
            }
            var plist: [String: Any] = [
                "OS_ELIGIBILITY_DOMAIN_BEMBIDION": domain(4, mask: devicePolicy, code: 3),
                "OS_ELIGIBILITY_DOMAIN_FOUNDATION_MODELS": domain(2, mask: models, code: 2)
            ]
            if let core {
                plist["OS_ELIGIBILITY_DOMAIN_GREYMATTER"] = ["os_eligibility_answer_t": core, "status": language]
            }
            return Eligibility(try PropertyListSerialization.data(fromPropertyList: plist, format: .binary, options: 0))
        }
        var s = base
        s.partner = Partner(selection: .chatGPT, enabled: true, chatGPT: .blocked, qwen: .notBlocked)
        var check = Acceptance()
        check.observed = .qwen
        check.composer = .qwen
        var count = 0
        for regional in 0..<8 {
            for model in 0..<8 {
                s.eligibility = try sample(regional, model)
                func expected(_ mask: Int) -> [Eligibility.Input] {
                    fields.enumerated().compactMap { index, input in
                        (mask & (1 << index)) == 0 ? nil : input
                    }
                }
                precondition(s.eligibility.policy == .mainland)
                precondition(s.eligibility.policyInputs == expected(regional) && s.eligibility.modelInputs == expected(model))
                precondition(s.regionExplanation.contains("与 CH/A 一致") == (regional & 1 != 0))
                precondition(s.regionExplanation.contains("仅设备端模型") == (regional & 1 == 0 && model & 1 != 0))
                precondition(s.review(check) == .serviceRegion && !s.report(check).contains("never-export-this"))
                precondition(!s.report(check).contains("OS_ELIGIBILITY") && !s.report(check).contains("手动通过"))
                precondition(Change.allCases.allSatisfy { !s.allows($0, observed: .qwen, composer: .qwen) })
                count += 1
            }
        }
        precondition(count == 64)
        for malformed in [nil, "4", 4.0, true, 6] as [Any?] {
            let partial = try sample(1, 0, core: malformed)
            precondition(!partial.readable && partial.policyInputs == [.device] && partial.policy == .mainland)
        }
        for (device, siri, match, expected) in [
            (3, 3, 3, Eligibility.Language.matched), (3, 3, 2, .mismatch),
            (2, 3, 3, .device), (3, 2, 3, .siri), (2, 2, 3, .both), (3, 3, 9, .unknown)
        ] {
            s.eligibility = try sample(1, 1, language: [
                "OS_ELIGIBILITY_INPUT_DEVICE_LANGUAGE": device,
                "OS_ELIGIBILITY_INPUT_SIRI_LANGUAGE": siri,
                "OS_ELIGIBILITY_INPUT_DEVICE_AND_SIRI_LANGUAGE_MATCH": match
            ])
            precondition(s.eligibility.language == expected)
            precondition((s.review(check) == .language) == expected.needsReview)
        }
        s.partner = Partner(selection: .qwen, enabled: false, chatGPT: .notBlocked, qwen: .notBlocked)
        precondition(!s.allows(.chooseChatGPT, observed: .qwen, composer: .qwen))
        s = base
        let preferences: [Any?] = [nil, true, false, "false"]
        for external in preferences {
            for writing in preferences {
                for managed in [true, false] {
                    let access = Partner.Access(integrations: .init(external), writing: .init(writing), managed: managed)
                    let qwen = Partner.Provider.qwen.rawValue
                    let gpt = Partner.Provider.chatGPT.rawValue
                    s.partner = Partner.parse(selection: qwen, settings: [gpt: ["unavailable": false], qwen: ["unavailable": false]],
                                              enabled: false, restricted: false, backup: .none, access: access)
                    let deny = external as? Bool == false || writing as? Bool == false
                    let pause = managed || deny || external is String || writing is String
                    precondition(s.partner.restricted == pause && access.denied == deny)
                    precondition((s.review(check) == .restrictions) == deny)
                    precondition(s.allows(.chooseChatGPT, observed: .qwen, composer: .qwen) == !pause)
                }
            }
        }
        s = base
        s.partner = Partner(selection: .qwen, enabled: false, chatGPT: .notBlocked, qwen: .notBlocked)
        let foreground = LabModel()
        foreground.state = s
        foreground.evidence = check
        foreground.propose(.chooseChatGPT)
        precondition(foreground.proposal != nil)
        var changed = s
        changed.eligibility = try sample(0, 0, language: ["OS_ELIGIBILITY_INPUT_DEVICE_AND_SIRI_LANGUAGE_MATCH": 2])
        foreground.reconcileProvider(changed, after: s)
        precondition(foreground.proposal == nil && foreground.evidence == Acceptance())
        precondition(!changed.allows(.chooseChatGPT, observed: .qwen, composer: .qwen))
        changed.owned = true
        precondition(changed.allows(.remove, observed: .qwen))
        print("PASS 64 regional inputs, partial data, 6 language states, 32 access combinations and stale consent")
    }

    @MainActor static func checkSessionReload(_ domestic: Snapshot) throws {
        func eligibility(_ regional: Int?, _ model: Int?, labels: Any? = nil,
                         blocked: Bool = false, core: Int = 4) throws -> Eligibility {
            var data: [String: Any] = ["OS_ELIGIBILITY_DOMAIN_GREYMATTER": ["os_eligibility_answer_t": core]]
            if let regional { data["OS_ELIGIBILITY_DOMAIN_BEMBIDION"] = ["os_eligibility_answer_t": regional] }
            if let labels { data["OS_ELIGIBILITY_DOMAIN_AI_LABELING"] = ["os_eligibility_answer_t": labels] }
            if let model {
                data["OS_ELIGIBILITY_DOMAIN_FOUNDATION_MODELS"] = [
                    "os_eligibility_answer_t": model,
                    "status": ["OS_ELIGIBILITY_INPUT_DEVICE_REGION_CODE": blocked ? 2 : 3]
                ] as [String: Any]
            }
            return Eligibility(try PropertyListSerialization.data(fromPropertyList: data, format: .binary, options: 0))
        }
        let mainland = try eligibility(4, 2)
        let byLabel = try eligibility(2, 4, labels: 4)
        let byInput = try eligibility(nil, 2, blocked: true)
        let clear = try eligibility(2, 4)
        precondition(clear.policy == .other)
        precondition([mainland, byLabel].allSatisfy { $0.policy == .mainland })
        precondition(byInput.policy == .regional && byInput.modelInputs == [.device] && byInput.policyInputs.isEmpty)
        let unknown = try [eligibility(nil, nil), eligibility(2, nil), eligibility(nil, 4),
                           eligibility(2, 2), eligibility(2, 4, labels: "bad"), eligibility(2, 4, core: 2)]
        precondition(unknown.allSatisfy { $0.policy == .unknown })
        precondition(SessionRegion(" cn\n") == .mainland && SessionRegion("RoW") == .other)
        precondition(SessionRegion("CN_UNKNOWN") == .unknown && SessionRegion(nil) == .unknown)
        var s = domestic
        s.sessionRegion = SessionRegion("CN")
        s.eligibility = clear
        s.region = .us
        precondition(!s.allows(.reloadSession, observed: .qwen)) // deviceNotEligible
        s.readiness = .ready
        let stale = s
        var count = 0
        for data in unknown + [mainland, byLabel, byInput, clear] {
            for cache in [SessionRegion.mainland, .unknown, .other] {
                s.eligibility = data
                s.sessionRegion = cache
                for region in [Region.mainland, .unknown, .us, .other] {
                    s.region = region
                    for observation in Observation.allCases {
                        for composer in ComposeProvider.allCases {
                            let qwenUI = (observation == .qwen && composer != .chatGPT && composer != .writeWithSiri) ||
                                (observation == .enabled && composer == .qwen)
                            let expected = data == clear && cache == .mainland && (region == .us || region == .other) && qwenUI
                            precondition(s.allows(.reloadSession, observed: observation, composer: composer) == expected)
                            count += 1
                        }
                    }
                }
            }
        }
        precondition(count == 4320)
        s = stale
        s.protection = .limited
        precondition(!s.offersExperiment(.qwen))
        s.owned = true
        s.installed = true
        s.startupFiles = true
        s.locationStore = true
        s.region = .us
        precondition(!s.offersExperiment(.qwen) && s.allows(.remove, observed: .qwen) && s.allows(.restore, observed: .qwen))
        s.conflict = true
        precondition(!s.allows(.reloadSession, observed: .qwen))
        s = stale
        s.version = .init(majorVersion: 27, minorVersion: 2, patchVersion: 9)
        precondition(!s.allows(.reloadSession, observed: .qwen))
        let model = LabModel()
        model.state = stale
        model.evidence.observed = .qwen
        model.propose(.reloadSession)
        let original = model.proposal!
        model.confirm(original, consented: false)
        precondition(!model.busy && !model.reloadRequested)
        model.evidence.composer = .chatGPT
        model.confirm(original, consented: true)
        precondition(!model.busy && !model.reloadRequested && model.proposal == nil)
        model.evidence.composer = .qwen
        model.propose(.reloadSession)
        model.state?.sessionRegion = .other
        model.confirm(model.proposal!, consented: true)
        precondition(!model.busy && !model.reloadRequested && model.proposal == nil)
        let notice = Notice(.info, "")
        precondition(notice.verified(after: .reloadSession, snapshot: stale).kind == .warning)
        precondition(notice.verified(after: .reloadSession, snapshot: model.state!).text.contains("尚未验证"))
        var incomplete = stale
        incomplete.sessionRegion = .unknown
        precondition(notice.verified(after: .reloadSession, snapshot: incomplete).kind == .warning)
        incomplete.sessionRegion = .other
        incomplete.partner.chatGPT = .blocked
        precondition(notice.verified(after: .reloadSession, snapshot: incomplete).kind == .warning)
        model.state = stale
        model.propose(.reloadSession)
        precondition(model.proposal != nil)
        var changed = stale
        changed.region = .mainland
        model.reconcileProvider(changed, after: stale)
        precondition(model.proposal == nil && model.state == changed && model.evidence == Acceptance())
        let report = stale.report(model.evidence)
        precondition(report.contains("缓存仍指向大陆") && !report.contains("手动通过") && !report.contains("BEMBIDION"))
        print("PASS 4320 policy/cache/UI cases, recovery and stale session consent")
    }

    @MainActor static func main() throws {
        let root = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        try Components.verify(root)
        let modified = root.appendingPathComponent("Contents/Resources/enableMacosAI/install.sh")
        let original = try Data(contentsOf: modified)
        try (original + Data([10])).write(to: modified)
        do { try Components.verify(root); fatalError("Modified installer accepted") }
        catch { try original.write(to: modified) }
        try Components.verify(root)
        let resources = modified.deletingLastPathComponent()
        let injected = resources.appendingPathComponent("extra.txt")
        try Data("extra".utf8).write(to: injected)
        do { try Components.verify(root); fatalError("extra file") } catch {}
        try Components.verify(root, scope: .location)
        try FileManager.default.removeItem(at: injected)
        let relocated = root.appendingPathComponent("fixture-resource")
        try FileManager.default.moveItem(at: modified, to: relocated)
        try FileManager.default.createSymbolicLink(at: modified, withDestinationURL: relocated)
        do { try Components.verify(root); fatalError("link to identical content") } catch {}
        try FileManager.default.removeItem(at: modified)
        try FileManager.default.moveItem(at: relocated, to: modified)
        let bad = root.appendingPathComponent("Contents/Helpers/MacLocationHelper")
        try Data("dummy".utf8).write(to: bad)
        do { try Components.verify(root); fatalError("Unexpected helper accepted") } catch {}
        try Components.verify(root, scope: .region)
        print("PASS modified files, extra file, symlink and independent component recovery")
        var file = stat()
        file.st_uid = 0
        file.st_mode = S_IFDIR | 0o755
        precondition(Hardware.classify(file, expectedMode: 0o755) == .directory)
        file.st_mode = S_IFDIR | 0o777
        precondition(Hardware.classify(file) == .invalid)
        file.st_mode = S_IFLNK | 0o755
        precondition(Hardware.classify(file) == .invalid)
        file.st_mode = S_IFDIR | 0o755
        file.st_uid = 501
        precondition(Hardware.classify(file) == .invalid)
        print("PASS rejected untrusted receipts")

        let regular = Protection("System Integrity Protection status: enabled.")
        let limited = Protection("System Integrity Protection status: unknown (Custom Configuration).\nApple Internal: disabled\nKext Signing: disabled\nFilesystem Protections: enabled")
        precondition(regular == .standard && limited == .limited)
        precondition(Protection("System Integrity Protection status: unknown (Custom Configuration).\nKext Signing: disabled\nFilesystem Protections: disabled") == .unsafe)
        precondition(Protection("System Integrity Protection status: disabled.") == .unsafe)
        precondition(Protection("") == .unknown && Region("ch/a\0junk") == .mainland && Region(nil) == .unknown)
        precondition(Region("unknown") == .unknown && Region("??/A") == .unknown && Region("J/A") == .other)
        precondition(Protection("Kext Signing: disabled") == .unknown)
        var state = Snapshot()
        state.regionAssetsOK = true
        state.locationAssetsOK = true
        state.version = .init(majorVersion: 27, minorVersion: 2, patchVersion: 9)
        state.region = .mainland
        state.protection = limited
        precondition(!state.allows(.install, observed: .qwen))
        state.version = .init(majorVersion: 27, minorVersion: 3, patchVersion: 0)
        var domestic = state
        domestic.protection = regular
        domestic.readiness = .ineligible
        domestic.eligibility.readable = true
        try checkSessionReload(domestic)
        checkProviderReload(domestic)
        checkNativeSetup(domestic)
        try checkRegionalInputs(domestic)
        checkPartner(domestic)
        let demo = LabModel()
        demo.state = domestic
        demo.evidence.observed = .qwen
        precondition(domestic.next(demo.evidence).contains("SIP 已开启"))
        precondition(!domestic.offersExperiment(.qwen) && !domestic.offersExperiment(.absent))
        precondition(domestic.caution == nil && domestic.eligibility.hint.contains("资格未确认"))
        for action in Change.allCases {
            demo.propose(action)
            precondition(demo.proposal == nil)
        }
        for support in WritingSupport.allCases {
            for answer in Proofread.allCases {
                demo.evidence.proofread = answer
                let report = domestic.report(demo.evidence, support: support)
                precondition(report.contains("deviceNotEligible") && !report.contains("modelNotReady"))
                precondition(report.contains("资格未确认") && report.contains(support.rawValue))
                precondition(report.contains("手动校对 " + answer.rawValue) && !report.contains(Proofread.sample))
                precondition(!demo.evidence.confirmed && !report.contains("手动通过"))
                precondition(report.contains("ChatGPT · Siri 未确认 · 写作工具 未确认"))
            }
        }
        demo.evidence.observed = .enabled
        precondition(demo.evidence.proofread == .untested && !demo.evidence.confirmed)
        precondition(domestic.next(demo.evidence).contains("验收"))
        precondition(domestic.next(Acceptance()).contains("Qwen"))
        precondition(Readiness.pending.reason == "modelNotReady")
        precondition(Proofread.tooShort.guidance.contains("尚无测试结论"))
        precondition(Proofread.sample.split(separator: " ").count > 35)
        print("PASS mainland 27.3 no writes, independent AppKit support and proofread matrix (15 cases)")
        demo.evidence.observed = .qwen
        demo.evidence.proofread = .works
        for provider in ComposeProvider.allCases {
            demo.evidence.composer = provider
            let report = domestic.report(demo.evidence, support: .supported)
            precondition(report.contains("手动校对 返回结果") && report.contains("创作入口 " + provider.rawValue))
            precondition(!report.contains("手动通过") && !demo.evidence.confirmed)
        }
        demo.evidence.observed = .enabled
        precondition(demo.evidence.composer == .unchecked && demo.evidence.proofread == .untested)
        demo.evidence.siri = true
        demo.evidence.composer = .chatGPT
        precondition(!demo.evidence.confirmed)
        demo.evidence.writing = true
        precondition(demo.evidence.confirmed)
        demo.evidence.composer = .qwen
        precondition(!demo.evidence.writing && !demo.evidence.canVerifyWriting && !demo.evidence.confirmed)
        demo.evidence.writing = true
        precondition(!demo.evidence.confirmed && !domestic.report(demo.evidence).contains("写作工具 手动通过"))
        demo.evidence.composer = .chatGPT
        precondition(!demo.evidence.confirmed)
        var cases = 0
        for observation in Observation.allCases {
            for provider in ComposeProvider.allCases {
                for hasSiriAnswer in [false, true] {
                    for hasDraft in [false, true] {
                        var step = Acceptance()
                        step.observed = observation
                        step.composer = provider
                        step.proofread = .works
                        // Even stale checks or a successful proofread cannot override either OS label.
                        step.siri = hasSiriAnswer
                        step.writing = hasDraft
                        let valid = observation == .enabled && provider == .chatGPT && hasSiriAnswer && hasDraft
                        precondition(step.confirmed == valid)
                        let actual = domestic.report(step, support: .supported)
                        precondition(actual.contains(NativeVerdict.confirmed.rawValue) == valid)
                        if observation == .qwen && provider == .qwen {
                            precondition(step.verdict == .bothQwen && actual.contains("Siri 和创作均显示千问"))
                        }
                        if observation == .enabled && (provider == .qwen || provider == .writeWithSiri) {
                            precondition(step.verdict == .composeMissing)
                        }
                        if observation == .enabled && provider == .unchecked {
                            precondition(step.verdict == .composePending)
                        }
                        cases += 1
                    }
                }
            }
        }
        precondition(cases == 144)
        print("PASS 144 native cases require both OS providers and both real-result attestations")
        print("PASS Compose labels cannot verify ChatGPT, provider changes clear previous writing results")
        precondition(state.allows(.install, observed: .qwen))
        for observed in [Observation.unchecked, .available, .enabled, .pending] {
            precondition(!state.allows(.install, observed: observed))
        }
        for protection in [Protection.standard, .unsafe, .unknown] {
            state.protection = protection
            precondition(!state.allows(.install, observed: .qwen))
        }
        state.protection = limited
        for readiness in [Readiness.off, .pending] {
            state.readiness = readiness
            precondition(!state.allows(.install, observed: .qwen))
        }
        state.readiness = .ready
        state.inventoryUnknown = true
        precondition(!state.allows(.install, observed: .absent))
        state.inventoryUnknown = false
        state.conflict = true
        precondition(!state.allows(.install, observed: .qwen) && !state.allows(.remove, observed: .qwen))
        state.conflict = false
        let sample: [String: Any] = ["OS_ELIGIBILITY_DOMAIN_GREYMATTER": [
            "os_eligibility_answer_t": 2, "status": ["OS_ELIGIBILITY_INPUT_EXTERNAL_BOOT_DRIVE": 2]
        ] as [String: Any]]
        state.eligibility = Eligibility(try PropertyListSerialization.data(fromPropertyList: sample, format: .binary, options: 0))
        precondition(state.eligibility.externalBoot && !state.allows(.install, observed: .qwen))
        precondition(state.eligibility.hint.contains("外置启动"))
        state.eligibility = Eligibility(Data("invalid".utf8))
        precondition(!state.eligibility.denied && !state.eligibility.externalBoot)
        precondition(state.eligibility.hint.contains("无法读取"))
        state.installed = true
        state.owned = true
        precondition(!state.allows(.install, observed: .absent) && !state.allows(.locate, observed: .qwen))
        state.region = .us
        precondition(!state.allows(.locate, observed: .qwen))
        state.startupFiles = true
        precondition(state.allows(.locate, observed: .qwen) && state.allows(.refresh, observed: .qwen))
        state.locationStore = true
        state.protection = .standard
        precondition(state.allows(.restore, observed: .enabled) && state.allows(.remove, observed: .unchecked))
        state.regionAssetsOK = false
        precondition(state.allows(.restore, observed: .qwen) && !state.allows(.remove, observed: .qwen))
        state.regionAssetsOK = true
        state.locationAssetsOK = false
        precondition(!state.allows(.restore, observed: .absent) && state.allows(.remove, observed: .absent))
        state.locationAssetsOK = true
        state.version = .init(majorVersion: 28, minorVersion: 0, patchVersion: 0)
        precondition(state.supported)
        print("PASS version, SIP, region, foreign installation, startup disk, restore paths")
        var evidence = Acceptance()
        state.readiness = .ready
        precondition(!evidence.confirmed)
        evidence.observed = .enabled
        evidence.siri = true
        precondition(!evidence.confirmed)
        precondition(!evidence.canVerifyWriting)
        evidence.composer = .chatGPT
        evidence.writing = true
        precondition(evidence.confirmed)
        evidence.observed = .qwen
        precondition(!evidence.confirmed && !evidence.siri && !evidence.writing)
        precondition(!state.report(evidence).contains("手动通过"))
        let approval = RegionSpoofParser.classify(command: .install, exitCode: 0, rawOutput: "需要你先手动批准一次")
        precondition(Components.regionResult(approval, .install).text.contains("批准"))
        let partial = BuiltInLocationRunner.parseApplyOutput("applied|country_error:mock", preset: .applePark, localeNote: "")
        precondition(Components.locationResult(partial).text.contains("部分完成"))
        let cancel = RegionSpoofParser.classify(command: .install, exitCode: 1, rawOutput: "User canceled. (-128)")
        precondition(Components.regionResult(cancel, .install).text.contains("取消"))
        print("PASS approval, cancellation, partial rollback and independent manual acceptance")

        for output in ["", "unknown", "applied|country_applied:JP", "applied|country_applied:US|unrelated"] {
            let apply = BuiltInLocationRunner.parseApplyOutput(output, preset: .applePark, localeNote: "")
            let restore = BuiltInLocationRunner.parseRestoreOutput(output, localeNote: "")
            precondition(Components.locationResult(apply).kind == .failure && Components.locationResult(restore).kind == .failure)
        }
        let restored = BuiltInLocationRunner.parseRestoreOutput("restored|country_restored", localeNote: "")
        precondition(Components.locationResult(restored).kind == .info)
        let clean = BuiltInLocationRunner.parseRestoreOutput("nothing", localeNote: "")
        precondition(Components.locationResult(clean).text.contains("未找到"))
        let rejected = RegionSpoofParser.classify(command: .uninstall, exitCode: 1, rawOutput: "已移除 kext")
        precondition(Components.regionResult(rejected, .remove).kind == .failure)
        let raw = "/Users/fixture/private/xyz"
        let failed = Components.regionResult(.failed(message: raw, log: raw), .refresh)
        precondition(!failed.text.contains(raw))
        precondition(!Components.locationResult(.failed(raw)).text.contains(raw))
        precondition(Notice(.info, "").verified(after: .remove, snapshot: state).kind == .failure)
        precondition(Notice(.info, "").verified(after: .install, snapshot: Snapshot()).kind == .failure)
        print("PASS unknown results fail closed, conflicting outcomes rejected, logs redacted")
        let model = LabModel()
        model.state = state
        model.propose(.install)
        precondition(model.proposal == nil)
        model.propose(.remove)
        let proposal = model.proposal!
        model.confirm(proposal, consented: false)
        precondition(!model.busy)
        model.proposal = nil
        model.propose(.restore)
        model.confirm(proposal, consented: true)
        precondition(!model.busy)
        model.proposal = nil
        model.propose(.restore)
        model.proposal?.expires = .now.advanced(by: .seconds(-1))
        model.confirm(model.proposal!, consented: true)
        precondition(!model.busy && model.proposal == nil)
        model.propose(.remove)
        model.state?.installed = false
        model.confirm(model.proposal!, consented: true)
        precondition(!model.busy && model.proposal == nil)
        print("PASS denied, missing, stale, expired and changed consent")
        if CommandLine.arguments.contains("--window") {
            let app = NSApplication.shared
            app.setActivationPolicy(.regular)
            let delegate = LabDelegate()
            app.delegate = delegate
            Task { @MainActor in
                for _ in 0..<80 {
                    if delegate.model.state != nil, let window = delegate.window, window.isVisible {
                        precondition(!delegate.model.busy && delegate.model.proposal == nil)
                        precondition(delegate.model.evidence == Acceptance() && NSApp.modalWindow == nil)
                        window.performClose(nil)
                        precondition(!window.isVisible)
                        _ = delegate.applicationShouldHandleReopen(app, hasVisibleWindows: false)
                        precondition(window.isVisible)
                        print("PASS read-only host window opened and reopened without authorization")
                        exit(0)
                    }
                    try? await Task.sleep(for: .milliseconds(160))
                }
                fatalError("Host UI did not open")
            }
            app.run()
        }
    }
}
