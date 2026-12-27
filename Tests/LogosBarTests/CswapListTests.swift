import Foundation
import Testing
@testable import LogosBar

@Suite struct CswapListTests {
    @Test func emptyList() throws {
        let result = try read(#"{"schemaVersion":1,"activeAccountNumber":null,"accounts":[]}"#)
        #expect(result.accounts.isEmpty)
        #expect(result.active == nil)
    }

    // spectra-scenario: cswap-switcher / Distinguish organizations
    @Test func sameEmailDifferentOrganizations() throws {
        let result = try CswapList.decode(CswapFixtures.list(), exitCode: 0)
        let found = result.accounts.filter { $0.matches(" TEST@Example.org ") }
        #expect(found.map(\.id.number) == [2, 7])
        #expect(found.map(\.id.organizationUuid) == ["lab", "studio"])
        #expect(found.map(\.organizationName) == ["Lab", "Studio"])
        #expect(found.filter { $0.matches("stud") }.map(\.id.number) == [7])
        #expect(result.active?.id.number == 2)
    }

    @Test func personalAccountWithoutActiveLogin() throws {
        let result = try read("""
        {"schemaVersion":1,"activeAccountNumber":null,"extra":42,"accounts":[
            {"number":7,"email":"a@example.org","organizationUuid":"","active":false,
             "alias":"Design","usageStatus":"unavailable","usage":null,"futureField":{}}
        ]}
        """)
        #expect(result.active == nil)
        let account = try #require(result.accounts.first)
        #expect(account.id.organizationUuid.isEmpty)
        #expect(account.matches("desi"))
        #expect(account.matches("7"))
        #expect(account.matches("  "))
        #expect(!account.matches("Lab"))
        #expect(account.usage == nil)
    }

    @Test func usageAndMissingFields() throws {
        let result = try read("""
        {"schemaVersion":1,"activeAccountNumber":2,"accounts":[
          {"number":2,"email":"a@example.org","organizationUuid":"","active":true,"usageStatus":"ok",
           "usage":{"fiveHour":{"pct":42.5,"resetsAt":"2026-12-20T07:00:00Z"},"sevenDay":{"pct":null},
                    "scoped":[{"name":"Fable","pct":94,"resetsAt":"2026-12-23T00:00:00Z"}]}},
          {"number":7,"email":"b@example.org","organizationUuid":"","active":false,
           "usage":{"fiveHour":{"pct":true},"sevenDay":{"pct":"90"},"scoped":[null,{"name":"Opus"}]}}
        ]}
        """)
        let account = try #require(result.active)
        #expect(account.usageStatus == "ok")
        #expect(account.usage?.fiveHour?.pct == 42.5)
        #expect(account.usage?.fiveHour?.resetsAt == "2026-12-20T07:00:00Z")
        #expect(account.usage?.sevenDay?.pct == nil)
        #expect(account.usage?.scoped?.first?.name == "Fable")
        #expect(account.usage?.scoped?.first?.pct == 94)
        let incomplete = try #require(result.accounts.first { $0.id.number == 7 })
        #expect(incomplete.usage?.fiveHour?.pct == nil)
        #expect(incomplete.usage?.sevenDay?.pct == nil)
        #expect(incomplete.usage?.scoped?.first?.name == "Opus")
    }

    @Test(arguments: ["2", "1.0", "1e0", "true", "null", #""1""#])
    func rejectUnsupportedVersion(_ version: String) {
        #expect(throws: CswapListError.unsupportedSchema) {
            try read(#"{"schemaVersion":\#(version),"activeAccountNumber":null,"accounts":[]}"#)
        }
    }

    @Test(arguments: [
        (#""number":7"#, #""number":2"#),
        (#""number":7"#, #""number":0"#),
        (#""number":7"#, #""number":-1"#),
        (#""number":7"#, #""number":7.0"#),
        (#""number":7"#, #""number":true"#),
        (#""number":7,"#, ""),
        (#""organizationUuid":"studio","#, ""),
        (#""organizationUuid":"studio""#, #""organizationUuid":null"#),
        (#""organizationUuid":"studio""#, #""organizationUuid":"  ""#),
        (#""email":"test@example.org","#, ""),
        (#""email":"test@example.org""#, #""email":"  ""#),
        (#""active":false,"#, ""),
        (#""active":false"#, #""active":0"#),
        (#""active":false"#, #""active":true"#),
        (#""activeAccountNumber":2,"#, ""),
        (#""activeAccountNumber":2"#, #""activeAccountNumber":2.0"#),
        (#""activeAccountNumber":2"#, #""activeAccountNumber":null"#),
        (#""activeAccountNumber":2"#, #""activeAccountNumber":7"#),
        (#""activeAccountNumber":2"#, #""activeAccountNumber":8"#)
    ])
    func invalidIdentityOrActiveFlags(original: String, replacement: String) {
        let input = String(decoding: CswapFixtures.list(), as: UTF8.self)
        let broken = input.replacingOccurrences(of: original, with: replacement)
        #expect(throws: CswapListError.invalidList) { try read(broken) }
    }

    @Test func rejectsErrorsWithoutExposingContents() {
        #expect(throws: CswapListError.commandFailed) {
            try CswapList.decode(CswapFixtures.list(), exitCode: 1)
        }
        #expect(throws: CswapListError.commandFailed) {
            try read(#"{"schemaVersion":1,"error":{"message":"me@example.org"}}"#)
        }
        #expect(throws: CswapListError.invalidList) { try read("not json") }
        #expect(throws: CswapListError.invalidList) { try read(#"{"schemaVersion":1,"activeAccountNumber":null}"#) }
    }

    @Test(arguments: ["2", "true", #""2""#])
    func emptyListCannotReferenceAnActiveAccount(_ active: String) {
        #expect(throws: CswapListError.invalidList) {
            try read(#"{"schemaVersion":1,"activeAccountNumber":\#(active),"accounts":[]}"#)
        }
    }

    private func read(_ input: String) throws -> CswapList {
        try CswapList.decode(Data(input.utf8), exitCode: 0)
    }
}
