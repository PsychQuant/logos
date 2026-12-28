import Foundation
import Testing

@Suite("Waits in tests (#176)")
struct TestWaitTests {
    @Test("a wait that nobody ends fails the test and goes on")
    func givesUp() async {
        await withKnownIssue {
            let value = await waitInTest(atMost: .milliseconds(50), otherwise: "late") { _ in }
            #expect(value == "late")
        } matching: { "\($0)".contains("Nothing ended this wait") }
    }

    @Test("a wait that was ended says nothing, also after its limit")
    func ends() async throws {
        let value = await waitInTest(atMost: .milliseconds(50), otherwise: "late") { wait in
            wait.resume(returning: "in time")
            wait.resume(returning: "again")
        }
        #expect(value == "in time")
        try await Task.sleep(for: .milliseconds(150))
    }

    @Test("a cancelled task goes on waiting")
    func isNotCancelled() async throws {
        let (started, start) = AsyncStream.makeStream(of: TestWait<String>.self)
        let task = Task { await waitInTest(otherwise: "late") { start.yield($0) } }
        var waits = started.makeAsyncIterator()
        let wait = try #require(await waits.next())
        task.cancel()
        try await Task.sleep(for: .milliseconds(50))
        wait.resume(returning: "answered")
        #expect(await task.value == "answered")
    }
}
