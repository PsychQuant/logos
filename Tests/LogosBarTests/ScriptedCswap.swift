import Foundation
import Testing
@testable import LogosBar

/// A single-use pause point for deterministic overlapping calls, with a bounded wait for mistakes.
actor CswapGate {
    private var waiting: CheckedContinuation<Void, Never>?
    private var released = false

    func pause() async {
        if released { return }
        await withCheckedContinuation { waiting = $0 }
    }

    func waitForArrival() async {
        let limit = ContinuousClock.now + .seconds(10)
        while waiting == nil && ContinuousClock.now < limit {
            try? await Task.sleep(for: .milliseconds(5))
        }
        if waiting == nil {
            released = true
            Issue.record("Expected the fake command to reach its pause point")
        }
    }

    func resume() {
        released = true
        waiting?.resume()
        waiting = nil
    }
}

actor ScriptedCswap: CswapRunning {
    nonisolated let executableURL: URL? = URL(filePath: "/fixture/cswap")
    struct Step: Sendable {
        let response: Result<CswapOutput, CswapProcessError>
        var gate: CswapGate?
        var pending = false

        static func reply(_ data: Data, exitCode: Int32 = 0, gate: CswapGate? = nil, pending: Bool = false) -> Self {
            Step(response: .success(CswapOutput(data: data, exitCode: exitCode)), gate: gate, pending: pending)
        }

        static func list(_ active: Int = 2, gate: CswapGate? = nil) -> Self {
            .reply(CswapFixtures.list(active: active), gate: gate)
        }

        static func failure(_ error: CswapProcessError) -> Self { Step(response: .failure(error)) }

        static let suggestion = Self.reply(Data(
            #"{"schemaVersion":1,"event":"switch","dryRun":true,"to":{"number":7,"email":"test@example.org"}}"#.utf8))
        static let success = Self.reply(Data(
            #"{"schemaVersion":1,"switched":true,"reason":"switched","to":{"number":7,"email":"test@example.org"}}"#.utf8))
    }

    private var steps: [Step]
    private(set) var commands: [CswapCommand] = []
    init(_ steps: [Step]) { self.steps = steps }

    func perform(_ command: CswapCommand, onPending: @escaping @Sendable () -> Void) async throws -> CswapOutput {
        commands.append(command)
        let step = try #require(steps.first)
        steps.removeFirst()
        if step.pending { onPending() }
        await step.gate?.pause()
        return try step.response.get()
    }
}
