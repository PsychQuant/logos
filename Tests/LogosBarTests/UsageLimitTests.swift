import Foundation
import Testing
@testable import LogosBar

@Suite struct UsageLimitTests {
    private func row(_ properties: String = "", weeklyOnly: Bool = false) throws -> UsageComparison {
        let window = weeklyOnly ? "" : #""fiveHour":{"pct":12},"#
        let data = Data("""
        {"schemaVersion":1,"activeAccountNumber":null,"accounts":[
            {"number":7,"email":"lab@example.org","organizationUuid":"studio","active":false,
            \(properties)"usageStatus":"ok","usage":{\(window)"sevenDay":{"pct":45}}}
        ]}
        """.utf8)
        let list = try CswapList.decode(data, exitCode: 0)
        return UsageComparison(account: try #require(list.accounts.first), now: Date())
    }

    @Test func accountPolicySurvivesJSONWithoutChangingTheIdentity() throws {
        let normal = try row().account
        let limited = try row(#""threshold":80,"#).account
        let held = try row(#""disabled":true,"#).account
        #expect(normal.id == limited.id && normal.id == held.id)
        #expect(normal != limited)
        #expect(normal != held)
        #expect(normal.threshold == .inherited && normal.rotationDisabled == false)
        #expect(limited.threshold == .custom(80) && held.rotationDisabled == true)
    }

    private func config(_ shared: String = "90.0", weekly: String = "null",
                        version: String = "1", extra: String = "") throws -> UsageLimits {
        let settings = Data("""
        {"schemaVersion":\(version),"settings":[
          {"key":"autoswitch.threshold","value":\(shared),"isSet":false},
          {"key":"autoswitch.weeklyThreshold","value":\(weekly),"isSet":\(weekly != "null")},
          {"key":"future.option","value":"ignore"}\(extra)]}
        """.utf8)
        return try UsageLimits.decode(settings, exitCode: 0)
    }

    // spectra-scenario: switcher-usage-limits / Resolve the active limits
    @Test func accountThenWeeklyTakePrecedence() throws {
        let settings = try config()
        let standard = settings.effective(for: try row())
        #expect(standard.fiveHour == 90 && standard.weekly == 90)
        let account = try row(#""threshold":80,"#)
        let custom = settings.effective(for: account)
        #expect(custom.fiveHour == 80 && custom.weekly == 80)
        let separate = try config(weekly: "95")
        #expect(separate.effective(for: account).fiveHour == 80)
        #expect(separate.effective(for: account).weekly == 95)
        let ultra = try row(#""threshold":82.5,"#, weeklyOnly: true)
        #expect(settings.effective(for: ultra).fiveHour == nil)
        #expect(settings.effective(for: ultra).weekly == 82.5)
        #expect(separate.effective(for: ultra).weekly == 95)
        #expect(try config("40", weekly: "99.9").common == 40)
        #expect(try config("99.9", weekly: "50").weekly == 50)
    }

    // spectra-scenario: switcher-usage-limits / Handle missing or malformed data
    @Test func malformedOverridesStayUnknown() throws {
        for value in ["true", #""85""#, "39.9", "100", "null"] {
            let malformed = try row("\"threshold\":\(value),\"disabled\":1,")
            #expect(malformed.account.threshold == .invalid)
            #expect(malformed.account.rotationDisabled == nil)
            #expect(try config().effective(for: malformed).weekly == nil)
            #expect(try config(weekly: "95").effective(for: malformed).weekly == 95)
            #expect(malformed.account.id.number == 7)
        }
        for bad in ["true", #""90""#, "39.9", "100", "null"] {
            #expect(throws: UsageLimits.InvalidSettings.self) { try config(bad) }
        }
        for bad in ["true", #""50""#, "49.9", "100"] {
            #expect(throws: UsageLimits.InvalidSettings.self) { try config(weekly: bad) }
        }
        #expect(throws: UsageLimits.InvalidSettings.self) { try config(version: "2") }
        #expect(throws: UsageLimits.InvalidSettings.self) {
            try config(extra: #",{"key":"autoswitch.threshold","value":65,"isSet":true}"#)
        }
        #expect(throws: UsageLimits.InvalidSettings.self) {
            try UsageLimits.decode(Data(#"{"schemaVersion":1,"settings":[]}"#.utf8), exitCode: 0)
        }
    }
}
