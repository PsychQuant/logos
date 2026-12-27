import Foundation
import Observation

@Observable
@MainActor
public final class AutoHandleEngine {

    @ObservationIgnored private let rules: [AutoHandleRule]
    /// The cooldown and the runaway check are about one prompt that comes again, so sessions
    /// that show the same prompt at the same time do not count against each other (#152).
    private struct Source: Hashable {
        let rule: String
        let session: UUID?
    }

    @ObservationIgnored private var fireHistory: [Source: [Date]] = [:]
    @ObservationIgnored private let persistence: SettingsPersistence?
    @ObservationIgnored private let now: () -> Date
    private static let filename = "autohandle.json"

    public private(set) var disabledRuleIDs: Set<String> = []
    public private(set) var lastFiredRule: AutoHandleRule?

    public init(
        rules: [AutoHandleRule] = AutoHandleRule.defaultRuleset,
        persistence: SettingsPersistence? = SettingsPersistence(),
        now: @escaping () -> Date = Date.init
    ) {
        self.rules = rules
        self.now = now
        self.persistence = persistence
        if let p = persistence,
           let dto: PersistedDTO = try? p.load(from: Self.filename) {
            self.disabledRuleIDs = Set(dto.disabledRuleIDs)
        }
    }

    /// Process a new chunk of PTY output of one session. Returns bytes to inject back
    /// into its PTY stdin (or nil if no rule fires).
    public func processChunk(_ text: String, in session: UUID? = nil) -> [UInt8]? {
        let now = now()
        for rule in rules where !disabledRuleIDs.contains(rule.id) {
            guard rule.matches(text) else { continue }
            let source = Source(rule: rule.id, session: session)
            let earlier = fireHistory[source] ?? []
            // Cooldown check
            if let last = earlier.last, now.timeIntervalSince(last) < rule.cooldown {
                continue
            }
            fireHistory[source] = earlier + [now]
            forgetFires(before: now)
            // Runaway check: 3+ fires within 30s → transient disable (NOT persisted)
            let recent = fireHistory[source, default: []].filter { now.timeIntervalSince($0) < 30 }
            if recent.count >= 3 {
                disabledRuleIDs.insert(rule.id)
                // Intentionally no save here — runaway disables reset on relaunch
            }
            lastFiredRule = rule
            return rule.responseBytes
        }
        return nil
    }

    /// Forgets what no check of its rule needs any more, also of sessions that are gone.
    private func forgetFires(before now: Date) {
        let cooldowns = Dictionary(rules.map { ($0.id, $0.cooldown) }) { max($0, $1) }
        fireHistory = Dictionary(uniqueKeysWithValues: fireHistory.compactMap { source, dates in
            let kept = dates.filter { now.timeIntervalSince($0) < max(30, cooldowns[source.rule] ?? 0) }
            return kept.isEmpty ? nil : (source, kept)
        })
    }

    /// User-initiated disable. Persists across launches.
    public func disableRule(id: String) {
        disabledRuleIDs.insert(id)
        saveUserToggleState()
    }

    /// User-initiated enable. Persists across launches.
    public func enableRule(id: String) {
        disabledRuleIDs.remove(id)
        saveUserToggleState()
    }

    public var rulesCount: Int { rules.count }

    /// Derived: armed if all rules active; partial if some disabled; disabled if all disabled.
    public var currentStatus: StatusBarViewModel.AutoHandleStatus {
        if disabledRuleIDs.isEmpty {
            return .armed
        } else if disabledRuleIDs.count == rules.count {
            return .disabled
        } else {
            return .partial
        }
    }

    private func saveUserToggleState() {
        let dto = PersistedDTO(disabledRuleIDs: Array(disabledRuleIDs).sorted())
        try? persistence?.save(dto, to: Self.filename)
    }

    private struct PersistedDTO: Codable {
        let disabledRuleIDs: [String]
    }
}
