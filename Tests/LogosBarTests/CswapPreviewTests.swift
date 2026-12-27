import Foundation
import Testing
@testable import LogosBar

@Suite struct CswapPreviewTests {
    private static let poll = #"{"schemaVersion":1,"event":"poll","active":{"number":2,"email":"test@example.org"}}"#
    private static let suggestion = #"{"schemaVersion":1,"event":"switch","to":{"number":7,"email":"next@example.org","extra":1},"dryRun":true,"trigger":"at-limit","unknown":[1,2]}"#

    // spectra-scenario: cswap-switcher / A suggested account differs from the first row
    @Test func suggestsTheMatchingAccountRatherThanTheFirstRow() throws {
        let lines = [
            Self.poll,
            #"{"schemaVersion":1,"event":"future-kind","to":"ignored"}"#,
            Self.suggestion,
        ].joined(separator: "\r\n") + "\r\n"
        let result = try CswapPreview.decode(Data(lines.utf8), exitCode: 0) { number, email in
            [2: "test@example.org", 7: "next@example.org"][number] == email
        }
        #expect(result == .suggested(7))
    }

    // spectra-scenario: cswap-switcher / No reliable recommendation
    @Test(arguments: [
        (Int32(2), #"{"schemaVersion":1,"event":"no-switch","reason":"below-threshold"}"#, CswapPreview.noChange),
        (Int32(2), #"{"schemaVersion":1,"event":"no-switch","error":null}"#, CswapPreview.noChange),
        (Int32(3), #"{"schemaVersion":1,"event":"no-switch","reason":"no-candidates"}"#, CswapPreview.blocked),
        (Int32(3), #"{"schemaVersion":1,"event":"all-exhausted"}"#, CswapPreview.blocked),
        (Int32(3), poll, CswapPreview.blocked),
    ])
    func nonSwitchingResults(code: Int32, line: String, expected: CswapPreview) throws {
        let result = try CswapPreview.decode(Data(line.utf8), exitCode: code) { _, _ in
            Issue.record("沒有建議帳號時不應查找切換目標")
            return false
        }
        #expect(result == expected)
    }

    @Test func priorityCanSkipAStaleCandidateBeforeSuggestingAnother() throws {
        let skipped = #"{"schemaVersion":1,"event":"no-switch","reason":"stale-usage"}"#
        let result = try CswapPreview.decode(Data((skipped + "\n" + Self.suggestion).utf8), exitCode: 0) {
            $0 == 7 && $1 == "next@example.org"
        }
        #expect(result == .suggested(7))
    }

    @Test(arguments: [
        (2, "next@example.org"),
        (7, "different@example.org"),
    ])
    func rejectsAccountOutsideCurrentList(number: Int, email: String) {
        #expect(throws: CswapPreview.Failure.unavailable) {
            try CswapPreview.decode(Data(Self.suggestion.utf8), exitCode: 0) { $0 == number && $1 == email }
        }
    }

    @Test(arguments: [
        suggestion.replacingOccurrences(of: #""dryRun":true,"#, with: ""),
        suggestion.replacingOccurrences(of: "true", with: "false"),
        suggestion.replacingOccurrences(of: "true", with: "1"),
        suggestion.replacingOccurrences(of: "true", with: #""true""#),
        suggestion.replacingOccurrences(of: ":7", with: ":true"),
        suggestion.replacingOccurrences(of: ":7", with: ":0"),
        suggestion.replacingOccurrences(of: ":7", with: ":7.0"),
        suggestion.replacingOccurrences(of: "next@example.org", with: ""),
        suggestion.replacingOccurrences(of: "next@example.org", with: "   "),
        suggestion.replacingOccurrences(of: #""email""#, with: #""other""#),
        suggestion.replacingOccurrences(of: #""to""#, with: #""from""#),
        suggestion.replacingOccurrences(of: #""schemaVersion":1"#, with: #""schemaVersion":2"#),
        suggestion.replacingOccurrences(of: #""schemaVersion":1"#, with: #""schemaVersion":"1""#),
        suggestion.replacingOccurrences(of: #""schemaVersion":1"#, with: #""schemaVersion":true"#),
        suggestion.replacingOccurrences(of: #""schemaVersion":1"#, with: #""schemaVersion":1.0"#),
        suggestion.replacingOccurrences(of: #""schemaVersion":1,"#, with: ""),
    ])
    func rejectsMalformedSwitch(line: String) {
        #expect(throws: CswapPreview.Failure.unavailable) {
            try CswapPreview.decode(Data(line.utf8), exitCode: 0) { _, _ in true }
        }
    }

    private static let conflicts: [(Int32, String)] = [
        (1, suggestion), (2, suggestion), (3, suggestion),
        (9, poll), (0, poll), (2, ""), (3, "not JSON"),
        (0, suggestion + "\n" + suggestion),
        (0, suggestion + "\n" + suggestion.replacingOccurrences(of: ":7", with: ":2")),
        (0, suggestion + "\n" + #"{"schemaVersion":1,"event":"no-switch"}"#),
        (0, #"{"schemaVersion":1,"event":"no-switch","reason":"cooldown"}"# + "\n" + suggestion),
        (0, #"{"schemaVersion":1,"event":"all-exhausted"}"# + "\n" + suggestion),
        (0, suggestion + "\n" + #"{"schemaVersion":1,"event":"error","message":"private"}"#),
        (0, #"{"schemaVersion":1,"event":"poll","error":{"message":"private"}}"# + "\n" + suggestion),
        (0, suggestion + "\n" + #"{"schemaVersion":2,"event":"poll"}"#),
        (0, suggestion + "\ntruncated"),
        (2, #"{"schemaVersion":1,"event":"error"}"#),
        (2, #"{"schemaVersion":1,"event":"  "}"#),
        (2, #"{"schemaVersion":1,"event":"all-exhausted"}"#),
        (3, #"{"schemaVersion":1,"error":{"message":"private"}}"#),
    ]

    @Test(arguments: conflicts)
    func rejectsConflictsAndSanitizesErrors(code: Int32, lines: String) {
        #expect(throws: CswapPreview.Failure.unavailable) {
            try CswapPreview.decode(Data(lines.utf8), exitCode: code) { _, _ in true }
        }
    }
}
