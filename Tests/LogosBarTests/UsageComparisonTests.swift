import Foundation
import Testing
@testable import LogosBar

@Suite struct UsageComparisonTests {
    /// All fixtures share midnight UTC, including the reset exactly at the boundary.
    private static let now = Date(timeIntervalSince1970: 1_797_724_800)

    private func comparisons() throws -> [UsageComparison] {
        let list = try CswapList.decode(Data("""
        {"schemaVersion":1,"activeAccountNumber":null,"accounts":[
          {"number":1,"email":"a@example.org","organizationUuid":"","active":false,"usageStatus":"ok",
           "usage":{"fiveHour":{"pct":100,"resetsAt":"2026-12-20T01:00:00Z"},
                    "sevenDay":{"pct":50,"resetsAt":"2026-12-20T10:00:00.000000+00:00"}}},
          {"number":2,"email":"b@example.org","organizationUuid":"","active":false,"usageStatus":"ok",
           "usage":{"fiveHour":{"pct":10},"sevenDay":{"pct":20,"resetsAt":"2026-12-20T10:00:00Z"},
                    "scoped":[{"name":"Opus","pct":94,"resetsAt":"2026-12-20T03:00:00Z"}]}},
          {"number":3,"email":"c@example.org","organizationUuid":"","active":false,"usageStatus":"ok",
           "usage":{"fiveHour":{"pct":50},"sevenDay":{"pct":75,"resetsAt":"2026-12-20T13:00:00+08:00"}}},
          {"number":4,"email":"d@example.org","organizationUuid":"","active":false,"usageStatus":"ok",
           "usage":{"fiveHour":{"pct":0}}},
          {"number":5,"email":"e@example.org","organizationUuid":"","active":false,"usageStatus":"ok",
           "usage":{"fiveHour":{"pct":65},"sevenDay":{"pct":100,"resetsAt":"2026-12-20T00:00:00Z"}}}
        ]}
        """.utf8), exitCode: 0)
        return list.accounts.map { UsageComparison(account: $0, now: Self.now) }
    }

    // spectra-scenario: cswap-switcher / Compare known and unavailable windows
    // spectra-scenario: cswap-switcher / Compare known and unavailable windows / Weekly urgency with ties and missing readings
    @Test(arguments: 0..<5)
    func weeklyUrgencyWithTiesAndMissingReadings(index: Int) throws {
        let rows = try comparisons()
        let scores: [Double?] = [5, 2, 5, nil, .infinity]
        let row = rows[index]
        #expect(row.urgency == scores[index])
        #expect(row.fiveHour?.utilizationPercent == [100, 10, 50, 0, 65][index])
        let ordered = UsageComparison.ordered(rows, by: .weeklyUrgency)
        #expect(ordered[index].id.number == [2, 1, 3, 5, 4][index])
    }

    @Test func scopedLimitAndAccountOrder() throws {
        let rows = try comparisons()
        #expect(UsageComparison.ordered(rows, by: .registry).map(\.id.number) == [1, 2, 3, 4, 5])
        #expect(rows[1].sevenDay?.utilizationPercent == 20)
        #expect(rows[1].scoped.first?.window?.utilizationPercent == 94)
        #expect(rows[1].scoped.first?.window?.id == "weekly_scoped:Opus")
        #expect(rows[3].sevenDay == nil)
    }

    @Test func missingModelReadingsKeepTheirName() throws {
        let list = try CswapList.decode(Data("""
        {"schemaVersion":1,"activeAccountNumber":null,"accounts":[
          {"number":7,"email":"a@example.org","organizationUuid":"","active":false,"usageStatus":"ok",
           "usage":{"scoped":[{"name":"Opus","pct":null,"resetsAt":"2026-12-20T14:00:00Z"}]}}
        ]}
        """.utf8), exitCode: 0)
        let row = UsageComparison(account: try #require(list.accounts.first), now: Self.now)
        #expect(row.scoped.first?.label == "Opus")
        #expect(row.scoped.first?.window == nil)
        #expect(row.urgency == nil)
    }

    @Test func missingAndStaleValuesDoNotBecomeZeroOrARecommendation() throws {
        let list = try CswapList.decode(Data("""
        {"schemaVersion":1,"activeAccountNumber":null,"accounts":[
          {"number":1,"email":"a@example.org","organizationUuid":"","active":false,"usageStatus":"unavailable",
           "usage":{"sevenDay":{"pct":100,"resetsAt":"2026-12-20T14:00:00Z"}}},
          {"number":2,"email":"b@example.org","organizationUuid":"","active":false,"usageStatus":"ok",
           "usage":{"fiveHour":{"pct":-1},"sevenDay":{"pct":42.5,"resetsAt":"bad date"}}}
        ]}
        """.utf8), exitCode: 0)
        let rows = list.accounts.map { UsageComparison(account: $0, now: Self.now) }
        #expect(rows[0].sevenDay == nil)
        #expect(rows[1].fiveHour == nil)
        #expect(rows[1].sevenDay?.utilizationPercent == 43)
        #expect(rows[1].sevenDay?.resetsAt == nil)
        #expect(rows.allSatisfy { $0.urgency == nil })
    }

    private func comparison(status: String = "ok", usage: String) throws -> UsageComparison {
        let data = Data("""
        {"schemaVersion":1,"activeAccountNumber":null,"accounts":[
          {"number":4,"email":"test@example.org","organizationUuid":"","active":false,
           "plan":{"label":"Ultra"},"usageStatus":"\(status)","usage":\(usage),
           "lastGoodUsage":{"sevenDay":{"pct":44}}}
        ]}
        """.utf8)
        let list = try CswapList.decode(data, exitCode: 0)
        return UsageComparison(account: try #require(list.accounts.first), now: Self.now)
    }

    // spectra-scenario: cswap-switcher / Weekly-only account
    @Test func absentFiveHourWindowUsesOnlyTheWeeklyColumns() throws {
        let row = try comparison(usage: """
        {"sevenDay":{"pct":44,"resetsAt":"2026-12-20T08:00:00Z"},
         "scoped":[{"name":"Fable","pct":20,"resetsAt":"2026-12-20T08:00:00Z"}]}
        """)
        #expect(row.display == .weeklyOnly)
        #expect(row.columnCount == 2)
        #expect(row.sevenDay?.utilizationPercent == 44)
        #expect(row.scoped.first?.window?.utilizationPercent == 20)
        #expect(row.urgency == 7)
        let single = try comparison(usage: #"{"sevenDay":{"pct":0}}"#)
        #expect(single.display == .weeklyOnly)
        #expect(single.columnCount == 1)
    }

    // spectra-scenario: cswap-switcher / Unknown and zero remain distinct
    @Test(arguments: [
        (#"{"pct":0}"#, Int?.some(0)), (#"{"pct":22}"#, 22), (#"{"pct":null}"#, nil),
        (#"{"pct":"0"}"#, nil), ("null", nil), ("false", nil), ("{}", nil)
    ])
    func reportedFiveHourReadingsStayVisible(_ session: String, expected: Int?) throws {
        let row = try comparison(usage: #"{"fiveHour":\#(session),"sevenDay":{"pct":44}}"#)
        #expect(row.display == .standard)
        #expect(row.columnCount == 2)
        #expect(row.fiveHour?.utilizationPercent == expected)
    }

    // spectra-scenario: cswap-switcher / The usage could not be read / what stays unknown
    @Test(arguments: [
        ("ok", "{}"), ("ok", "null"), ("ok", #"{"sevenDay":{"pct":null}}"#),
        ("ok", #"{"sevenDay":{"pct":44},"rejected":{"retryAfterS":60}}"#),
        ("unavailable", #"{"sevenDay":{"pct":44}}"#)
    ])
    func incompleteUsageIsNotEvidenceOfAnAbsentLimit(status: String, usage: String) throws {
        let row = try comparison(status: status, usage: usage)
        #expect(row.display == .standard)
        #expect(row.fiveHour == nil)
    }

    // spectra-scenario: cswap-switcher / Login is required
    @Test func reloginOverridesStaleValues() throws {
        let row = try comparison(status: "relogin_required", usage: #"{"sevenDay":{"pct":44}}"#)
        #expect(row.display == .reloginRequired)
        #expect(row.columnCount == 0)
        #expect(row.urgency == nil)
    }
}
