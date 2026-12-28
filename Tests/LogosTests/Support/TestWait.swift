import Foundation
import Testing

/// A wait in a test that somebody else ends, like `withCheckedContinuation`, but not for ever: after
/// a minute it records a failure with the name of the test and goes on with `fallback`. Without a
/// limit, one wake-up that never comes keeps `swift test` from ending and does not say where (#176).
///
/// It does not end when its task is cancelled. Some stand-ins are cancelled while they wait and have
/// to answer late all the same.
func waitInTest<Value: Sendable>(
    isolation: isolated (any Actor)? = #isolation, atMost limit: Duration = .seconds(60), otherwise fallback: Value,
    sourceLocation: SourceLocation = #_sourceLocation, _ start: (TestWait<Value>) -> Void
) async -> Value {
    await withCheckedContinuation { continuation in
        let wait = TestWait(continuation)
        wait.giveUp(after: limit, with: fallback, at: sourceLocation)
        start(wait)
    }
}

func waitInTest(
    isolation: isolated (any Actor)? = #isolation, atMost limit: Duration = .seconds(60),
    sourceLocation: SourceLocation = #_sourceLocation, _ start: (TestWait<Void>) -> Void
) async {
    await waitInTest(isolation: isolation, atMost: limit, otherwise: (), sourceLocation: sourceLocation, start)
}

final class TestWait<Value: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<Value, Never>?
    private var limit: Task<Void, Never>?

    fileprivate init(_ continuation: CheckedContinuation<Value, Never>) {
        self.continuation = continuation
    }

    /// Only the first call has an effect.
    func resume(returning value: Value) {
        take()?.resume(returning: value)
    }

    private func take() -> CheckedContinuation<Value, Never>? {
        lock.withLock {
            limit?.cancel()
            defer { continuation = nil }
            return continuation
        }
    }

    fileprivate func giveUp(after duration: Duration, with fallback: Value, at sourceLocation: SourceLocation) {
        // A plain `Task` still knows which test it belongs to.
        let task = Task {
            guard (try? await Task.sleep(for: duration)) != nil, let waiting = self.take() else { return }
            // Before the test goes on, which could end it.
            Issue.record("Nothing ended this wait within \(duration)", sourceLocation: sourceLocation)
            waiting.resume(returning: fallback)
        }
        lock.withLock { limit = task }
    }
}

extension TestWait where Value == Void {
    func resume() { resume(returning: ()) }
}
