import Foundation

/// Values are percentages already used. They guide cswap's auto-switcher
/// independently of the plan's actual quota.
struct UsageLimits: Equatable, Sendable {
    static let commonKey = "autoswitch.threshold"
    static let weeklyKey = "autoswitch.weeklyThreshold"
    static let commonRange = 40.0...99.9
    static let weeklyRange = 50.0...99.9

    enum AccountThreshold: Equatable, Sendable {
        case inherited, custom(Double), invalid

        init(_ raw: Any?) {
            guard let raw else { self = .inherited; return }
            guard let value = UsageLimits.percent(raw, in: commonRange) else {
                self = .invalid
                return
            }
            self = .custom(value)
        }
    }

    struct Effective: Equatable, Sendable {
        let fiveHour: Double?
        let weekly: Double?
    }

    let common: Double
    let commonIsSet: Bool
    let weekly: Double?

    /// A nil value means removing the override, not setting it to zero.
    enum Change: Equatable, Sendable {
        case common(Double?), weekly(Double?), account(Int, Double?)
    }

    enum Target: Equatable, Sendable {
        case common, weekly, account(CswapIdentity)

        var title: String {
            switch self {
            case .common: "共用上限"
            case .weekly: "每週上限"
            case .account(let identity): "帳號 #\(identity.number) 的上限"
            }
        }

        var identifier: String {
            switch self {
            case .common: "common"
            case .weekly: "weekly"
            case .account(let identity): String(identity.number)
            }
        }

        func request(value: String, reset: Bool) throws -> ToolRequest {
            var fields = ["mode": reset ? "unset" : "set"]
            if !reset { fields["value"] = value }
            switch self {
            case .common, .weekly:
                fields["key"] = self == .common ? UsageLimits.commonKey : UsageLimits.weeklyKey
                return try CswapTool.config.request(fields)
            case .account(let identity):
                fields["account"] = String(identity.number)
                return try CswapTool.threshold.request(fields)
            }
        }
    }

    static func valueText(_ value: Double) -> String {
        value.formatted(.number.locale(Locale(identifier: "en_US_POSIX"))
            .grouping(.never).precision(.fractionLength(0...12)))
    }

    func confirms(_ change: Change) -> Bool {
        switch change {
        case .common(let value):
            return value.map { commonIsSet && common == $0 } ?? !commonIsSet
        case .weekly(let value):
            return weekly == value
        case .account: return false
        }
    }

    func effective(for row: UsageComparison) -> Effective {
        let base: Double? = switch row.account.threshold {
        case .inherited: common
        case .custom(let value): value
        case .invalid: nil
        }
        return Effective(fiveHour: row.display == .standard ? base : nil, weekly: weekly ?? base)
    }

    struct InvalidSettings: Error {}

    private static func percent(_ raw: Any?, in range: ClosedRange<Double>) -> Double? {
        guard let number = raw as? NSNumber, CFGetTypeID(number) == CFNumberGetTypeID(),
              number.doubleValue.isFinite, range.contains(number.doubleValue) else { return nil }
        return number.doubleValue
    }

    static func decode(_ data: Data, exitCode: Int32) throws -> Self {
        guard exitCode == 0,
              let payload = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              CswapSchema.integer(payload["schemaVersion"]) == CswapSchema.version,
              payload["error"] == nil || payload["error"] is NSNull,
              let settings = payload["settings"] as? [[String: Any]] else { throw InvalidSettings() }

        func setting(_ key: String) throws -> (value: Any, isSet: Bool) {
            let matches = settings.filter { $0["key"] as? String == key }
            guard matches.count == 1, let row = matches.first, let raw = row["value"],
                  let isSet = CswapSchema.boolean(row["isSet"]) else { throw InvalidSettings() }
            return (raw, isSet)
        }

        let base = try setting(commonKey)
        let separate = try setting(weeklyKey)
        guard let common = percent(base.value, in: commonRange) else { throw InvalidSettings() }
        let weekly = percent(separate.value, in: weeklyRange)
        guard separate.isSet ? weekly != nil : separate.value is NSNull else { throw InvalidSettings() }
        return Self(common: common, commonIsSet: base.isSet, weekly: weekly)
    }
}
