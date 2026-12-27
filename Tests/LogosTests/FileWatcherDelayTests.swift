import Foundation
import Testing
@testable import Logos

/// #152: the config dir of an account changes for every session in it, so it may never be quiet.
@Suite("FileWatcher in a busy folder")
@MainActor
struct FileWatcherDelayTests {

    private final class Count {
        var value = 0
    }

    private func calls(maximumDelay: TimeInterval?) async throws -> Int {
        let count = Count()
        let watcher = FileWatcher(
            path: NSTemporaryDirectory() + "logos-busy", debounce: 2, maximumDelay: maximumDelay
        ) { count.value += 1 }
        // Never pauses for as long as the debounce.
        for _ in 0..<30 {
            watcher.handleFSEvent()
            try await Task.sleep(for: .milliseconds(50))
        }
        let calls = count.value
        watcher.stop()
        return calls
    }

    @Test("it reports in time although the changes never pause")
    func reportsInTime() async throws {
        #expect(try await calls(maximumDelay: 0.5) >= 1)
    }

    @Test("without a limit it waits for a pause, as a file that is being written needs")
    func waitsForPause() async throws {
        #expect(try await calls(maximumDelay: nil) == 0)
    }

    @Test("it also reports in time when its timer never gets a turn")
    func reportsWithoutTimer() async throws {
        let count = Count()
        let watcher = FileWatcher(
            path: NSTemporaryDirectory() + "logos-busy", debounce: 0.1, maximumDelay: 0.2
        ) { count.value += 1 }
        let start = Date()
        while Date().timeIntervalSince(start) < 0.5 { watcher.handleFSEvent() }
        #expect((1...4).contains(count.value))
        watcher.stop()
    }

    @Test("nothing is reported after it was stopped")
    func stopped() async throws {
        let directory = NSTemporaryDirectory() + "logos-stopped-\(UUID().uuidString)"
        try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(atPath: directory) }
        let count = Count()
        let watcher = FileWatcher(path: directory + "/x", debounce: 0.01) { count.value += 1 }
        watcher.start()
        try Data().write(to: URL(fileURLWithPath: directory + "/x"))
        // The change arrives while the main thread is busy, and is still waiting at the stop.
        usleep(400_000)
        watcher.stop()
        try await Task.sleep(for: .milliseconds(100))
        #expect(count.value == 0)
    }

    @Test("changes at the same time are reported once")
    func reportsOnce() async throws {
        let count = Count()
        let watcher = FileWatcher(
            path: NSTemporaryDirectory() + "logos-busy", debounce: 0.05, maximumDelay: 0.05
        ) { count.value += 1 }
        for _ in 0..<5 { watcher.handleFSEvent() }
        try await Task.sleep(for: .milliseconds(400))
        #expect(count.value == 1)
        watcher.stop()
    }
}
