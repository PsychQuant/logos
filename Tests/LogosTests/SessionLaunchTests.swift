import Foundation
import Testing
@testable import Logos

@Suite("Arguments for a conversation")
struct SessionLaunchTests {

    private static let id = "55555555-5555-5555-5555-555555555555"
    private static let other = "33333333-3333-3333-3333-333333333333"

    private static let first = "11111111-1111-1111-1111-111111111111"
    private static let fourth = "44444444-4444-4444-4444-444444444444"
    private static let fresh = "99999999-9999-9999-9999-999999999999"

    struct Row: Sendable {
        let conversation: String?
        /// It has a conversation, which was never used.
        var isUnused = false
        let saved: [String]
        let added: [String]
        /// The saved arguments that are passed on; `nil` for all.
        var left: [String]?
        let asksForReports: Bool
        let known: String?
    }

    // spectra-scenario: session-restore / Arguments at launch / arguments by situation
    @Test("arguments by situation", arguments: [
        Row(conversation: nil, saved: [], added: ["--session-id", fresh], asksForReports: true, known: fresh),
        Row(conversation: first, saved: [], added: ["--resume", first], asksForReports: true, known: first),
        Row(conversation: nil, saved: ["--settings", "s.json"], added: ["--session-id", fresh], asksForReports: false, known: fresh),
        Row(conversation: nil, saved: ["--session-id", other], added: [], asksForReports: true, known: other),
        Row(conversation: first, saved: ["--continue"], added: ["--resume", first], left: [], asksForReports: true, known: first),
        Row(conversation: first, saved: ["--resume=" + fourth], added: ["--resume", first], left: [], asksForReports: true, known: first),
        Row(conversation: nil, saved: ["--continue"], added: [], asksForReports: true, known: nil),
        Row(conversation: nil, saved: ["--settings", "s.json", "--session-id", id], added: [], asksForReports: false, known: id),
        Row(conversation: nil, isUnused: true, saved: ["--continue"], added: ["--session-id", fresh], left: [], asksForReports: true, known: fresh)
    ])
    func argumentsBySituation(_ row: Row) {
        let launch = SessionLaunch(continuing: row.conversation, newID: Self.fresh, saved: row.saved, isAnew: row.isUnused)
        let reports = row.asksForReports ? ["--settings", ConversationReports.settings] : []
        #expect(launch.arguments == row.added + reports + (row.left ?? row.saved))
        #expect(launch.conversation == row.known)
        #expect(launch.asksForReports == row.asksForReports)
    }

    @Test("other spellings also decide the conversation", arguments: [
        "-c", "-r", "--fork-session", "--session-id=3333", "--from-pr"
    ])
    func otherSpellings(_ argument: String) {
        let launch = SessionLaunch(continuing: nil, newID: "new", saved: ["--verbose", argument])
        #expect(launch.conversation == nil)
        #expect(launch.arguments.suffix(2) == ["--verbose", argument])
        #expect(!launch.arguments.dropLast(2).contains("--resume"))
    }

    @Test("an id among the saved arguments is known, unless claude makes another one", arguments: [
        (["--resume", id], id), (["--resume=" + id], id), (["-r", id], id), (["-r" + id], id), (["--session-id=" + id], id),
        (["--resume", id, "--fork-session"], nil), (["--resume", "fix login"], nil), (["--resume"], nil)
    ] as [([String], String?)])
    func namedConversation(saved: [String], known: String?) {
        #expect(SessionLaunch(continuing: nil, newID: "new", saved: saved).conversation == known)
    }

    @Test("what follows -- is the prompt")
    func prompt() {
        let saved = ["--continue", "--", "-review this", "--settings"]
        let fresh = SessionLaunch(continuing: nil, newID: "new", saved: ["--"] + saved.dropFirst(2))
        #expect(fresh.conversation == "new" && fresh.asksForReports)
        let anew = SessionLaunch(continuing: nil, newID: "new", saved: saved, isAnew: true)
        #expect(Array(anew.arguments.suffix(3)) == ["--", "-review this", "--settings"])
        #expect(!anew.arguments.contains("--continue"))
    }

    @Test("the value of another option is kept, also when it begins like -r")
    func valueOfAnotherOption() {
        let saved = ["--append-system-prompt", "-review this", "-r" + Self.id]
        let launch = SessionLaunch(continuing: "1111", newID: "new", saved: saved)
        #expect(Array(launch.arguments.suffix(2)) == ["--append-system-prompt", "-review this"])
    }

    @Test("a new conversation goes before the saved arguments", arguments: [
        ["--continue"], ["-c"], ["--resume", id], ["--resume=" + id], ["-r" + id], ["--session-id", id],
        ["--from-pr", "12", "--fork-session"]
    ])
    func anew(saved: [String]) {
        let launch = SessionLaunch(
            continuing: nil, newID: "new", saved: ["--verbose"] + saved + ["--model", "opus"], isAnew: true)
        #expect(launch.conversation == "new")
        #expect(launch.arguments == [
            "--session-id", "new", "--settings", ConversationReports.settings,
            "--verbose", "--model", "opus"
        ])
    }

    @Test("an argument that only starts the same decides nothing")
    func similarArguments() {
        let launch = SessionLaunch(
            continuing: nil, newID: "new", saved: ["--setting-sources", "user", "--resumes"])
        #expect(launch.conversation == "new")
        #expect(launch.asksForReports)
    }
}
