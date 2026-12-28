import Foundation
import Testing
@testable import LogosBar

@MainActor
@Suite struct SwitcherModelTests {
    // spectra-scenario: cswap-switcher / A stale selection cannot target another account
    @Test(arguments: [
        CswapFixtures.list(secondOrganization: "replaced"),
        Data(String(decoding: CswapFixtures.list(), as: UTF8.self)
            .replacingOccurrences(of: "test@example.org", with: "renamed@example.org").utf8),
        Data(#"{"schemaVersion":1,"activeAccountNumber":null,"accounts":[]}"#.utf8)
    ])
    func staleSelectionUpdatesListWithoutSwitching(changed: Data) async throws {
        let fake = ScriptedCswap([.list(), .reply(changed)])
        let model = SwitcherModel { fake }
        await model.refresh()
        let target = try #require(model.rows.last?.id)
        await model.switchLogin(to: target)
        #expect(model.status == .staleSelection)
        #expect(!model.rows.contains { $0.id == target })
        #expect(await fake.commands == [.list, .list])
    }

    // spectra-scenario: cswap-switcher / A stale selection cannot target another account / the login has expired meanwhile
    @Test func anAccountThatNeedsANewLoginMeanwhileIsNotSwitchedTo() async throws {
        let accounts = String(decoding: CswapFixtures.list(), as: UTF8.self)
        let last = try #require(accounts.range(of: "unavailable", options: .backwards))
        let expired = Data(accounts.replacingCharacters(in: last, with: "relogin_required").utf8)
        let fake = ScriptedCswap([.list(), .reply(expired)])
        let model = SwitcherModel { fake }
        await model.refresh()
        let target = try #require(model.rows.last?.id)
        await model.switchLogin(to: target)
        #expect(model.status == .staleSelection)
        #expect(model.rows.last?.id == target && model.rows.last?.display == .reloginRequired)
        #expect(await fake.commands == [.list, .list])
    }

    @Test func preflightFailureInvalidatesOldList() async throws {
        let fake = ScriptedCswap([.list(), .failure(.timedOut), .list()])
        let model = SwitcherModel { fake }
        await model.refresh()
        let target = try #require(model.rows.last?.id)
        await model.switchLogin(to: target)
        #expect(model.problem == .timedOut)
        #expect(!model.canAct)
        await model.switchLogin(to: target)
        #expect(await fake.commands == [.list, .list])
        await model.refresh()
        #expect(model.canAct)
        #expect(model.problem == nil)
    }

    // spectra-scenario: cswap-switcher / Already active
    @Test func targetAlreadyBecameActive() async throws {
        let fake = ScriptedCswap([.list(), .list(7)])
        let model = SwitcherModel { fake }
        await model.refresh()
        let target = try #require(model.rows.last?.id)
        await model.switchLogin(to: target)
        #expect(model.status == .alreadyActive)
        #expect(model.active?.id == target)
        #expect(await fake.commands == [.list, .list])
    }

    // spectra-scenario: cswap-switcher / Switch by identity
    @Test func duplicateActionsAndPanelReopenDoNotRunAnotherSwitch() async throws {
        let gate = CswapGate()
        var write = ScriptedCswap.Step.success
        write.gate = gate
        let fake = ScriptedCswap([.list(), .list(), write, .list(7)])
        let model = SwitcherModel { fake }
        await model.refresh()
        let target = try #require(model.rows.last?.id)
        let change = Task { await model.switchLogin(to: target) }
        await gate.waitForArrival()
        #expect(model.status.isBusy)
        #expect(!model.canAct)
        await model.switchLogin(to: target)
        await model.refresh()
        await model.preview()
        #expect(await fake.commands == [.list, .list, .switchAccount(7)])
        await gate.resume()
        await change.value
        #expect(!model.status.isBusy)
        #expect(await fake.commands == [.list, .list, .switchAccount(7), .list])
    }

    @Test func repeatedRefreshesShareOneLoad() async {
        let gate = CswapGate()
        let fake = ScriptedCswap([.list(gate: gate)])
        let model = SwitcherModel { fake }
        let first = Task { await model.refresh() }
        await gate.waitForArrival()
        #expect(model.refreshing)
        let second = Task { await model.refresh() }
        await Task.yield()
        await gate.resume()
        await first.value
        await second.value
        #expect(model.rows.count == 2)
        #expect(await fake.commands == [.list])
    }

    @Test func previousPreviewCannotOverrideNewData() async {
        let gate = CswapGate()
        var delayed = ScriptedCswap.Step.suggestion
        delayed.gate = gate
        let fake = ScriptedCswap([.list(), delayed, .list(7)])
        let model = SwitcherModel { fake }
        await model.refresh()
        let old = Task { await model.preview() }
        await gate.waitForArrival()
        await model.refresh()
        await gate.resume()
        await old.value
        #expect(model.active?.id.number == 7)
        #expect(model.suggestion == .idle)
        #expect(await fake.commands == [.list, .preview, .list])
    }

    @Test func failedPreviewLeavesListUsableButClearsOldSuggestion() async {
        let fake = ScriptedCswap([.list(), .suggestion, .failure(.timedOut), .suggestion, .list()])
        let model = SwitcherModel { fake }
        await model.refresh()
        await model.preview()
        #expect(model.suggestion == .result(.suggested(7)))
        await model.preview()
        #expect(model.suggestion == .unavailable)
        #expect(model.canAct)
        #expect(model.active?.id.number == 2)
        await model.preview()
        await model.refresh()
        #expect(model.suggestion == .idle)
        #expect(await fake.commands == [.list, .preview, .preview, .preview, .list])
    }

    // spectra-scenario: cswap-switcher / Unusable list
    @Test(arguments: [
        (ScriptedCswap.Step.failure(.notFound), SwitcherModel.Problem.notFound),
        (.failure(.launchFailed), .failed),
        (.failure(.timedOut), .timedOut),
        (.reply(Data(#"{"schemaVersion":2}"#.utf8)), .unsupportedVersion),
        (.reply(Data("invalid".utf8)), .invalidResponse),
        (.reply(CswapFixtures.list(), exitCode: 1), .failed)
    ])
    func unusableSnapshotDisablesActions(step: ScriptedCswap.Step, problem: SwitcherModel.Problem) async throws {
        let fake = ScriptedCswap([.list(), step])
        let model = SwitcherModel { fake }
        await model.refresh()
        let target = try #require(model.rows.last?.id)
        await model.refresh()
        #expect(model.problem == problem)
        #expect(model.active == nil)
        #expect(!model.canAct)
        await model.preview()
        await model.switchLogin(to: target)
        #expect(await fake.commands == [.list, .list])
    }
}
