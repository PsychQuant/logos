import Foundation
import Testing
@testable import Logos

/// Finding the transcript of a session among those of everything else (#152). The config dir of a
/// long-time user has tens of thousands of folders, and changes all the time.
@Suite("Transcript lookup")
struct TranscriptReaderTests {

    private let configDir = NSTemporaryDirectory() + "logos-transcripts-\(UUID().uuidString)"
    private let id = "7a2393fd-6edb-4e40-bc65-4c0550ef103c"
    private let line = """
        {"type":"assistant","message":{"model":"claude-opus-4-8","usage":{"input_tokens":7,"output_tokens":1}}}

        """

    private func write(_ folder: String) throws {
        let directory = "\(configDir)/projects/\(folder)"
        try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
        try line.write(toFile: "\(directory)/\(id).jsonl", atomically: true, encoding: .utf8)
    }

    @Test("claude names the folder after the path", arguments: [
        ("/Users/me/my.project_1", "-Users-me-my-project-1"),
        ("/Users/me/專案", "-Users-me---")
    ])
    func folderName(path: String, name: String) {
        #expect(ClaudeUsageReader.transcriptFolderName(of: path) == name)
    }

    @Test("a transcript in the expected folder is found without looking through the others")
    func expected() async throws {
        defer { try? FileManager.default.removeItem(atPath: configDir) }
        let scans = Counter()
        let reader = TranscriptReader(statusFile: nil, folder: "/no/such.folder", onScan: scans.add)
        #expect(await reader.read(configDir: configDir, sessionId: id) == nil)
        try write("-no-such-folder")
        #expect(await reader.read(configDir: configDir, sessionId: id)?.contextTokens == 7)
        #expect(scans.value == 1)
    }

    @Test("while there is no transcript, changes of other sessions do not make Logos look through all")
    func absent() async throws {
        let scans = Counter()
        let reader = TranscriptReader(statusFile: nil, folder: "/no/such.folder", onScan: scans.add)
        for _ in 0..<20 { _ = await reader.read(configDir: configDir, sessionId: id) }
        #expect(scans.value == 1)
    }

    @Test("a transcript in another folder is found, but not at once")
    func elsewhere() async throws {
        defer { try? FileManager.default.removeItem(atPath: configDir) }
        let clock = ManualClock()
        let reader = TranscriptReader(
            statusFile: nil, folder: "/no/such.folder", now: { clock.now })
        #expect(await reader.read(configDir: configDir, sessionId: id) == nil)
        try write("somewhere-else")
        #expect(await reader.read(configDir: configDir, sessionId: id) == nil)
        clock.advance(by: .seconds(61))
        #expect(await reader.read(configDir: configDir, sessionId: id)?.contextTokens == 7)
    }

    @Test("another conversation is looked for at once")
    func anotherConversation() async throws {
        defer { try? FileManager.default.removeItem(atPath: configDir) }
        let reader = TranscriptReader(statusFile: nil, folder: nil)
        #expect(await reader.read(configDir: configDir, sessionId: "another") == nil)
        try write("somewhere-else")
        #expect(await reader.read(configDir: configDir, sessionId: id)?.contextTokens == 7)
    }

    private final class Counter: @unchecked Sendable {
        private let lock = NSLock()
        private var count = 0
        var value: Int { lock.withLock { count } }
        func add() { lock.withLock { count += 1 } }
    }

    private final class ManualClock: @unchecked Sendable {
        private let lock = NSLock()
        private var time = ContinuousClock.now
        var now: ContinuousClock.Instant { lock.withLock { time } }
        func advance(by duration: Duration) { lock.withLock { time += duration } }
    }
}
