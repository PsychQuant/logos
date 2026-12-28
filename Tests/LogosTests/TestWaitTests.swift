import Foundation
import Testing

@Suite("Waits in tests (#176)")
struct TestWaitTests {
    /// Not one of the waits under test: these tests must end when those do not.
    private func result(of task: Task<String, Never>) async throws -> String {
        let (values, send) = AsyncStream.makeStream(of: String.self)
        Task { send.yield(await task.value) }
        let limit = Task { try await Task.sleep(for: .seconds(30)); send.finish() }
        defer { limit.cancel() }
        var iterator = values.makeAsyncIterator()
        return try #require(await iterator.next(), "The wait did not end")
    }

    @Test("a wait that nobody ends fails the test and goes on")
    func givesUp() async throws {
        try await withKnownIssue {
            let late = Task { await waitInTest(atMost: .milliseconds(50), otherwise: "late") { _ in } }
            let value = try await result(of: late)
            #expect(value == "late")
        } matching: { "\($0)".contains("Nothing ended this wait") }
    }

    @Test("a wait that is ended twice fails the test")
    func endsOnce() async {
        await withKnownIssue {
            let value = await waitInTest(otherwise: "late") { wait in
                wait.resume(returning: "in time")
                wait.resume(returning: "again")
            }
            #expect(value == "in time")
        } matching: { "\($0)".contains("ended twice") }
    }

    @Test("a cancelled task goes on waiting")
    func isNotCancelled() async throws {
        let (started, start) = AsyncStream.makeStream(of: Void.self)
        let kept = Kept()
        let task = Task {
            await waitInTest(atMost: .seconds(20), otherwise: "late") { wait in
                kept.wait = wait
                start.finish()
            }
        }
        for await _ in started {}
        task.cancel()
        try await Task.sleep(for: .milliseconds(50))
        kept.wait?.resume(returning: "answered")
        let value = try await result(of: task)
        #expect(value == "answered")
    }

    private final class Kept: @unchecked Sendable {
        var wait: TestWait<String>?
    }
}
