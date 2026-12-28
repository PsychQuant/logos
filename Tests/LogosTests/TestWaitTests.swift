import Foundation
import Testing

@Suite("Waits in tests (#176)")
struct TestWaitTests {
    /// Everything that waits in these tests runs in `work`, so that they end when the waits do not.
    private func result(of work: @escaping @Sendable () async -> String) async throws -> String {
        let (values, send) = AsyncStream.makeStream(of: String.self)
        Task { send.yield(await work()) }
        let limit = Task { try await Task.sleep(for: .seconds(30)); send.finish() }
        defer { limit.cancel() }
        var iterator = values.makeAsyncIterator()
        return try #require(await iterator.next(), "The wait did not end")
    }

    @Test("a wait that nobody ends fails the test and goes on")
    func givesUp() async throws {
        try await withKnownIssue {
            let value = try await result { await waitInTest(atMost: .milliseconds(50), otherwise: "late") { _ in } }
            #expect(value == "late")
        } matching: { "\($0)".contains("Nothing ended this wait") }
    }

    @Test("a wait that is ended twice fails the test")
    func endsOnce() async throws {
        try await withKnownIssue {
            let value = try await result {
                await waitInTest(otherwise: "late") { wait in
                    wait.resume(returning: "in time")
                    wait.resume(returning: "again")
                }
            }
            #expect(value == "in time")
        } matching: { "\($0)".contains("ended twice") }
    }

    /// Cancelling runs what is registered for it before it returns, so the answer after it comes second.
    @Test("a cancelled task goes on waiting")
    func isNotCancelled() async throws {
        let value = try await result {
            let (waits, started) = AsyncStream.makeStream(of: TestWait<String>.self)
            let task = Task { await waitInTest(atMost: .seconds(20), otherwise: "late") { started.yield($0) } }
            for await wait in waits {
                task.cancel()
                wait.resume(returning: "answered")
                break
            }
            return await task.value
        }
        #expect(value == "answered")
    }
}
