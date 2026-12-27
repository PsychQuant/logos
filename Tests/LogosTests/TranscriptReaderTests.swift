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
        #expect(await reader.read(configDir: configDir, sessionId: id)?.hasAnswer == false)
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
        #expect(await reader.read(configDir: configDir, sessionId: id)?.hasAnswer == false)
        try write("somewhere-else")
        #expect(await reader.read(configDir: configDir, sessionId: id)?.hasAnswer == false)
        clock.advance(by: .seconds(61))
        #expect(await reader.read(configDir: configDir, sessionId: id)?.contextTokens == 7)
    }

    @Test("the path in the report of claude is used")
    func reported() async throws {
        defer { try? FileManager.default.removeItem(atPath: configDir) }
        try write("a-name-that-claude-shortened")
        let report = configDir + "/conversation.json"
        let transcript = "\(configDir)/projects/a-name-that-claude-shortened/\(id).jsonl"
        try JSONEncoder().encode(["session_id": id, "transcript_path": transcript])
            .write(to: URL(fileURLWithPath: report))
        let scans = Counter()
        let reader = TranscriptReader(
            statusFile: nil, conversationFile: report, folder: "/no/such.folder", onScan: scans.add)
        #expect(await reader.read(configDir: configDir, sessionId: id)?.contextTokens == 7)
        #expect(scans.value == 0)
    }

    @Test("a transcript that was missed is looked for again later, however often it is missed")
    func retry() async throws {
        let clock = ManualClock()
        let reader = TranscriptReader(statusFile: nil, folder: nil, now: { clock.now })
        for _ in 0..<2 {
            #expect(await reader.read(configDir: configDir, sessionId: id)?.retryAfter == .seconds(60))
            clock.advance(by: .seconds(20))
            #expect(await reader.read(configDir: configDir, sessionId: id)?.retryAfter == .seconds(40))
            clock.advance(by: .seconds(41))
        }
    }

    @Test("once claude has reported where the transcript will be, the other folders are looked through only when something changes")
    func reportedButNotWritten() async throws {
        defer { try? FileManager.default.removeItem(atPath: configDir) }
        try FileManager.default.createDirectory(atPath: configDir, withIntermediateDirectories: true)
        let report = configDir + "/conversation.json"
        let transcript = "\(configDir)/projects/-work/\(id).jsonl"
        let clock = ManualClock()
        try JSONEncoder().encode(["session_id": id, "transcript_path": transcript])
            .write(to: URL(fileURLWithPath: report))
        let scans = Counter()
        let reader = TranscriptReader(
            statusFile: nil, conversationFile: report, folder: "/no/such.folder",
            now: { clock.now }, onScan: scans.add)
        #expect(await reader.read(configDir: configDir, sessionId: id) == nil)
        // A change within the minute can be the transcript in another folder.
        #expect(await reader.read(configDir: configDir, sessionId: id)?.retryAfter == .seconds(60))
        #expect(scans.value == 1)
        clock.advance(by: .seconds(61))
        #expect(await reader.read(configDir: configDir, sessionId: id) == nil)
        #expect(scans.value == 2)
        try write("-work")
        #expect(await reader.read(configDir: configDir, sessionId: id)?.contextTokens == 7)
        #expect(scans.value == 2)
    }

    @Test("a transcript that is no longer where claude reported it is found")
    func moved() async throws {
        defer { try? FileManager.default.removeItem(atPath: configDir) }
        try write("-moved")
        let report = configDir + "/conversation.json"
        try JSONEncoder().encode(["session_id": id, "transcript_path": "\(configDir)/projects/-work/\(id).jsonl"])
            .write(to: URL(fileURLWithPath: report))
        let reader = TranscriptReader(statusFile: nil, conversationFile: report, folder: nil)
        #expect(await reader.read(configDir: configDir, sessionId: id)?.contextTokens == 7)
    }

    @MainActor @Test("the status bar looks again without a change")
    func modelRetries() async throws {
        let reads = Counter()
        let model = SessionUsageModel(read: { _, _ in
            reads.add()
            return reads.value == 1
                ? .init(contextTokens: 0, contextMax: nil, hasAnswer: false, retryAfter: .milliseconds(30))
                : .init(contextTokens: 9, contextMax: 1_000_000)
        }, makeWatcher: { _, _, _ in NoWatcher() })
        model.track(configDir: configDir)
        for _ in 0..<100 where model.contextTokens == 0 { try await Task.sleep(for: .milliseconds(20)) }
        #expect(model.contextTokens == 9)
        model.track(configDir: nil)
    }

    @Test("an empty file is no sign of a conversation")
    func empty() async throws {
        defer { try? FileManager.default.removeItem(atPath: configDir) }
        let folder = URL(fileURLWithPath: configDir + "/projects/-work")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appending(component: id + ".jsonl")
        try Data().write(to: file)
        let reader = TranscriptReader(statusFile: nil, folder: "/work")
        #expect(await reader.read(configDir: configDir, sessionId: id)?.isWritten == false)
        #expect(!ClaudeUsageReader.hasContent(at: file) && !ClaudeUsageReader.hasContent(at: folder))
        try write("-work")
        #expect(await reader.read(configDir: configDir, sessionId: id)?.isWritten == true)
        #expect(ClaudeUsageReader.hasContent(at: file))
    }

    @Test("a transcript that is moved after it was read is found with that change")
    func movedLater() async throws {
        defer { try? FileManager.default.removeItem(atPath: configDir) }
        try write("-work")
        let reader = TranscriptReader(statusFile: nil, folder: "/work")
        #expect(await reader.read(configDir: configDir, sessionId: id)?.contextTokens == 7)
        try FileManager.default.moveItem(
            atPath: configDir + "/projects/-work", toPath: configDir + "/projects/-moved")
        #expect(await reader.read(configDir: configDir, sessionId: id)?.contextTokens == 7)
    }

    @MainActor @Test("a session that has ended is not looked for again")
    func noRetryAfterTheEnd() async throws {
        let reads = Counter()
        let model = SessionUsageModel(read: { _, _ in
            reads.add()
            return .init(contextTokens: 0, contextMax: nil, hasAnswer: false, retryAfter: .milliseconds(10))
        }, makeWatcher: { _, _, _ in NoWatcher() })
        model.track(configDir: configDir)
        model.stopWatching()
        await model.inFlightRefresh?.value
        try await Task.sleep(for: .milliseconds(200))
        #expect(reads.value == 1)
    }

    private final class NoWatcher: UsageWatching {
        func start() {}
        func stop() {}
    }

    @Test("a report about the conversation before says nothing about this one")
    func leftOverReports() async throws {
        defer { try? FileManager.default.removeItem(atPath: configDir) }
        try write("-work-alpha")
        let other = UUID().uuidString.lowercased()
        let status = configDir + "/status.json", report = configDir + "/conversation.json"
        try #"{"session_id":"\#(other)","context_window":{"context_window_size":1000000}}"#
            .write(toFile: status, atomically: true, encoding: .utf8)
        let foreign = "\(configDir)/projects/-work-alpha/\(other).jsonl"
        try Data().write(to: URL(fileURLWithPath: foreign))
        try JSONEncoder().encode(["session_id": id, "transcript_path": foreign])
            .write(to: URL(fileURLWithPath: report))
        let reader = TranscriptReader(
            statusFile: status, conversationFile: report, folder: "/work/alpha")
        let snapshot = try #require(await reader.read(configDir: configDir, sessionId: id))
        #expect(snapshot.contextTokens == 7)
        #expect(snapshot.contextMax == 200_000)
        #expect(await reader.read(configDir: configDir, sessionId: other)?.contextMax == 1_000_000)
    }

    @Test("the size of the context window is known before the first answer")
    func windowBeforeAnswer() async throws {
        defer { try? FileManager.default.removeItem(atPath: configDir) }
        try FileManager.default.createDirectory(atPath: configDir, withIntermediateDirectories: true)
        let status = configDir + "/status.json"
        try #"{"context_window":{"context_window_size":1000000}}"#
            .write(toFile: status, atomically: true, encoding: .utf8)
        let reader = TranscriptReader(statusFile: status, folder: nil)
        let snapshot = try #require(await reader.read(configDir: configDir, sessionId: id))
        #expect(snapshot.contextMax == 1_000_000)
        #expect(!snapshot.hasAnswer)
    }

    @Test("another conversation is looked for at once")
    func anotherConversation() async throws {
        defer { try? FileManager.default.removeItem(atPath: configDir) }
        let reader = TranscriptReader(statusFile: nil, folder: nil)
        #expect(await reader.read(configDir: configDir, sessionId: "another")?.hasAnswer == false)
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
