import Foundation
import Testing
@testable import Logos

@Suite("Reports from claude", .serialized)
@MainActor
struct ConversationReportTests {

    private let first = "11111111-1111-4111-8111-111111111111"
    private let second = "22222222-2222-4222-8222-222222222222"

    /// Runs the command of the hook the way `claude` does.
    private func report(_ json: String, for pane: UUID, _ reports: ConversationReports) throws {
        let settings = try JSONSerialization.jsonObject(with: Data(ConversationReports.settings.utf8))
        let hooks = (settings as? [String: Any])?["hooks"] as? [String: Any]
        let entry = ((hooks?["SessionStart"] as? [[String: Any]])?.first?["hooks"] as? [[String: Any]])?.first
        let process = Process(), input = Pipe(), output = Pipe()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", try #require(entry?["command"] as? String)]
        process.environment = reports.environment(for: pane)
        process.standardInput = input
        process.standardOutput = output
        try process.run()
        input.fileHandleForWriting.write(Data(json.utf8))
        try input.fileHandleForWriting.close()
        process.waitUntilExit()
        #expect(process.terminationStatus == 0)
        // What a hook prints becomes part of the conversation.
        #expect(output.fileHandleForReading.readDataToEndOfFile().isEmpty)
    }

    // spectra-scenario: session-restore / A cleared conversation / a report from claude
    @Test("a report from claude")
    func reportFromClaude() async throws {
        let bench = SessionBench()
        defer { bench.remove() }
        let account = try bench.account("a")
        bench.store.openProject(at: try bench.folder("alpha it's"), in: account)
        let pane = try #require(bench.activePane(account)?.id)
        bench.store.change(account) { sessions in
            sessions.update(pane: pane) { $0.conversation = first; $0.isUsed = true }
        }
        bench.transcripts = [first]
        let session = try #require(await bench.show(account).first)
        #expect(bench.terminals[0].argument("--resume") == first)
        let reports = ConversationReports(directory: bench.directory + "/reports")

        try report(#"{"session_id": "\#(second)", "source": "clear"}"#, for: session.id, reports)
        session.readReport()
        #expect(bench.activePane(account)?.conversation == second)
        #expect(bench.activePane(account)?.isUsed == false)

        for text in [#"{"session_id": "../x"}"#, #"{"session_id": 5}"#, "{}", "half"] {
            try report(text, for: session.id, reports)
            session.readReport()
            #expect(bench.activePane(account)?.conversation == second)
        }
        bench.restart()
        #expect(bench.activePane(account)?.conversation == second)
    }

    @Test("only the user can read the reports")
    func privateFolder() throws {
        let bench = SessionBench()
        defer { bench.remove() }
        let reports = ConversationReports(directory: bench.directory + "/reports")
        let pane = UUID()
        try reports.prepare(pane)
        let folder = try #require(reports.environment(for: pane).values.first)
        let attributes = try FileManager.default.attributesOfItem(
            atPath: (folder as NSString).deletingLastPathComponent)
        #expect((attributes[.posixPermissions] as? Int) == 0o700)
    }
}
