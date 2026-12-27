import Foundation
import LogosUsage

/// One projection per account per refresh. Searching and sorting never advance its clock.
struct UsageComparison: Identifiable, Sendable {
    enum Display { case standard, weeklyOnly, reloginRequired }
    var hasAction: Bool { !account.active || display == .reloginRequired }
    var display: Display {
        if account.usageStatus == "relogin_required" { return .reloginRequired }
        if sevenDay != nil, account.usage?.omitsFiveHourLimit == true { return .weeklyOnly }
        return .standard
    }

    var columnCount: Int {
        guard display != .reloginRequired else { return 0 }
        let meters = (display == .weeklyOnly ? 1 : 2) + scoped.count
        return meters > 3 ? 2 : meters
    }

    let account: CswapAccount
    var id: CswapIdentity { account.id }
    let fiveHour: UsageWindow?
    let sevenDay: UsageWindow?
    struct ModelLimit: Identifiable, Sendable {
        let label: String
        let window: UsageWindow?
        var id: String { label }
    }

    let scoped: [ModelLimit]
    let urgency: Double?

    init(account: CswapAccount, now: Date) {
        self.account = account
        let usage = account.usageStatus == "ok" ? account.usage : nil
        fiveHour = usage?.fiveHour?.window(id: "five_hour", label: "五小時")
        sevenDay = usage?.sevenDay?.window(id: "seven_day", label: "每週")
        var seen = Set<String>()
        scoped = (usage?.scoped ?? []).compactMap { reading in
            guard let name = reading.name?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !name.isEmpty, seen.insert(name).inserted else { return nil }
            return ModelLimit(label: name, window: reading.window(id: "weekly_scoped:\(name)", label: name))
        }
        let weekly = [sevenDay].compactMap { $0 } + scoped.compactMap(\.window)
        urgency = UsageSorting.weeklyRunway(in: PlanUsage(windows: weekly), now: now)
    }

    static func ordered(_ rows: [Self], by order: UsageSortOrder) -> [Self] {
        guard order == .weeklyUrgency else { return rows }
        // Swift's stable sort preserves cswap order for ties, including unknowns.
        return rows.sorted { lhs, rhs in
            guard let left = lhs.urgency else { return false }
            guard let right = rhs.urgency else { return true }
            return left < right
        }
    }
}

private extension CswapUsageWindow {
    func window(id: String, label: String) -> UsageWindow? {
        guard let pct, pct.isFinite, (0...100).contains(pct) else { return nil }
        let reset = resetsAt.flatMap { stamp in
            stamp.wholeMatch(of: Date.ISO8601FormatStyle())?.output
                ?? stamp.wholeMatch(of: Date.ISO8601FormatStyle(includingFractionalSeconds: true))?.output
        }
        return UsageWindow(id: id, label: label, utilization: pct, resetsAt: reset)
    }
}
