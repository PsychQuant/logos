import Foundation
import Testing
@testable import LogosBar

@MainActor
@Suite struct SwitchOutcomeTests {
    // spectra-scenario: cswap-switcher / Confirmed change
    // spectra-scenario: cswap-switcher / Report a rejected change
    @Test(arguments: [
        (ScriptedCswap.Step.success, ScriptedCswap.Step.list(7), SwitcherModel.Status.confirmed),
        (.reply(Data(#"{"schemaVersion":1,"switched":false,"reason":"already-active","to":{"number":7,"email":"test@example.org"}}"#.utf8)), .list(7), .alreadyActive),
        (.reply(Data(#"{"schemaVersion":1,"error":{"message":"not allowed"}}"#.utf8), exitCode: 1), .list(), .failed),
        (.reply(Data(), exitCode: 1), .list(7), .unconfirmed),
        (.success, .list(2), .unconfirmed),
        (.success, .reply(CswapFixtures.list(active: 7, secondOrganization: "other")), .unconfirmed),
        (.success, .failure(.timedOut), .unconfirmed),
        (.failure(.readFailed), .list(7), .unconfirmed)
    ])
    func reconcileExactlyOnce(
        write: ScriptedCswap.Step, readback: ScriptedCswap.Step, expected: SwitcherModel.Status
    ) async throws {
        let fake = ScriptedCswap([.list(), .suggestion, .list(), write, readback])
        let model = SwitcherModel { fake }
        await model.refresh()
        let target = try #require(model.rows.last?.id)
        await model.preview()
        await model.switchLogin(to: target)
        #expect(model.status == expected)
        #expect(model.suggestion == .idle)
        #expect(await fake.commands == [.list, .preview, .list, .switchAccount(7), .list])
        if case .success(let output) = readback.response {
            let actual = try CswapList.decode(output.data, exitCode: output.exitCode)
            #expect(model.active == actual.active)
        } else {
            #expect(model.active == nil)
            #expect(!model.canAct)
        }
    }

    // spectra-scenario: cswap-switcher / Confirmed change / reasons of a completed change
    @Test(arguments: [("", SwitcherModel.Status.confirmed), (#""reason":"switched","#, .confirmed),
                      (#""reason":"activated","#, .confirmed), (#""reason":"already-active","#, .unconfirmed)])
    func aCompletedChangeCanGiveAnyReasonButOne(reason: String, expected: SwitcherModel.Status) async throws {
        let json = #"{"schemaVersion":1,"switched":true,\#(reason)"to":{"number":7,"email":"test@example.org"}}"#
        let fake = ScriptedCswap([.list(), .list(), .reply(Data(json.utf8)), .list(7)])
        let model = SwitcherModel { fake }
        await model.refresh()
        await model.switchLogin(to: try #require(model.rows.last?.id))
        #expect(model.status == expected)
    }

    @Test(arguments: [
        "invalid",
        #"{"schemaVersion":true,"switched":true,"to":{"number":7,"email":"test@example.org"}}"#,
        #"{"schemaVersion":2,"switched":true,"to":{"number":7,"email":"test@example.org"}}"#,
        #"{"schemaVersion":1,"switched":1,"to":{"number":7,"email":"test@example.org"}}"#,
        #"{"schemaVersion":1,"switched":true,"to":{"number":7,"email":"other@example.org"}}"#,
        #"{"schemaVersion":1,"switched":true,"to":{"number":2,"email":"test@example.org"}}"#,
        #"{"schemaVersion":1,"switched":true,"to":{"number":7.0,"email":"test@example.org"}}"#,
        #"{"schemaVersion":1,"switched":true,"reason":"already-active","to":{"number":7,"email":"test@example.org"}}"#,
        #"{"schemaVersion":1,"switched":true,"error":{},"to":{"number":7,"email":"test@example.org"}}"#,
        #"{"schemaVersion":1,"switched":false,"reason":"blocked","to":{"number":7,"email":"test@example.org"}}"#
    ])
    func malformedResponseNeverConfirmsEvenWithMatchingReadback(_ json: String) async throws {
        let fake = ScriptedCswap([.list(), .list(), .reply(Data(json.utf8)), .list(7)])
        let model = SwitcherModel { fake }
        await model.refresh()
        let target = try #require(model.rows.last?.id)
        await model.switchLogin(to: target)
        #expect(model.status == .unconfirmed)
        #expect(model.active?.id == target)
        #expect(await fake.commands == [.list, .list, .switchAccount(7), .list])
    }

    // spectra-scenario: cswap-switcher / Delayed or contradictory result
    @Test func slowSwitchKeepsControlUntilReadback() async throws {
        let gate = CswapGate()
        var slow = ScriptedCswap.Step.success
        slow.gate = gate
        slow.pending = true
        let fake = ScriptedCswap([.list(), .list(), slow, .list(7)])
        let model = SwitcherModel { fake }
        await model.refresh()
        let target = try #require(model.rows.last?.id)
        let change = Task { await model.switchLogin(to: target) }
        await gate.waitForArrival()
        await Task.yield()
        #expect(model.status == .pending)
        #expect(!model.canAct)
        await model.switchLogin(to: target)
        await model.refresh()
        #expect(await fake.commands == [.list, .list, .switchAccount(7)])
        await gate.resume()
        await change.value
        #expect(model.status == .confirmed)
        #expect(model.active?.id == target)
        #expect(await fake.commands == [.list, .list, .switchAccount(7), .list])
    }
}
