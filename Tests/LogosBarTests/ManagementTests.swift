import Foundation
import Testing
@testable import LogosBar

@MainActor
@Suite struct ManagementTests {
    private static let expired = ScriptedCswap.Step.reply(Data("""
    {"schemaVersion":1,"activeAccountNumber":2,"accounts":[
       {"number":2,"email":"user@example.org","organizationUuid":"a","active":true,"usageStatus":"ok"},
       {"number":4,"email":"user@example.org","organizationUuid":"b","active":false,"usageStatus":"relogin_required"}
    ]}
    """.utf8))

    private func refreshed(_ org: String = "b") -> ScriptedCswap.Step {
        .reply(Data("""
        {"schemaVersion":1,"activeAccountNumber":2,"accounts":[
           {"number":2,"email":"user@example.org","organizationUuid":"a","active":true,"usageStatus":"ok"},
           {"number":4,"email":"user@example.org","organizationUuid":"\(org)","active":false,"usageStatus":"ok"}
        ]}
        """.utf8))
    }

    private func request() throws -> ToolRequest {
        try CswapTool.relogin.request(["account":"4", "browser":"1"])
    }

    // spectra-scenario: cswap-management / Relogin an expired row
    @Test func loginChecksIdentityAndRefreshesWithoutSwitching() async throws {
        let fake = ScriptedCswap([Self.expired, Self.expired, refreshed()])
        let model = SwitcherModel { fake }
        await model.refresh()
        let identities = model.rows.map(\.id)
        var calls = 0
        let result = await model.manage(try request(), expecting: identities, confirm: { _ in false }) { launch in
            calls += 1
            #expect(launch.executable.lastPathComponent == "cswap")
            #expect(launch.arguments == ["login", "4", "--browser"])
            #expect(launch.directory == FileManager.default.homeDirectoryForCurrentUser)
            #expect(launch.environment["TERM"] == "xterm-256color")
            #expect(launch.environment["CLAUDE_CONFIG_DIR"] == nil)
            #expect(model.status.isBusy)
            #expect(!model.canAct)
            await model.switchLogin(to: identities[1])
            await model.refresh()
            await model.preview()
            return 0
        }
        #expect(result == .loginVerified)
        #expect(calls == 1)
        #expect(model.active?.id.number == 2)
        #expect(model.rows.last?.account.usageStatus == "ok")
        #expect(model.canAct)
        #expect(await fake.commands == [.list,.list,.list])
    }

    // spectra-scenario: cswap-management / A slot changed
    @Test func neverActsOnReassignedIdentity() async throws {
        for action in [try request(), try CswapTool.swap.request(["account":"2", "otherAccount":"4"]),
                       try CswapTool.move.request(["account":"2","slot":"4"])] {
            let fake = ScriptedCswap([Self.expired, refreshed("different")])
            let model = SwitcherModel { fake }
            await model.refresh()
            let result = await model.manage(action, expecting: model.rows.map(\.id), confirm: { _ in true }) { _ in
                Issue.record("should not have launched a reassigned slot")
                return 0
            }
            #expect(result == .identityChanged)
            #expect(await fake.commands == [.list, .list])
        }
    }

    @Test func missingLoginOrFailedReadbackNeverReportsSuccess() async throws {
        for last in [Self.expired, refreshed("reassigned"), .failure(.timedOut)] {
            let fake = ScriptedCswap([Self.expired, Self.expired, last])
            let model = SwitcherModel { fake }
            await model.refresh()
            let result = await model.manage(try request(), expecting: model.rows.map(\.id),
                                            confirm: { _ in true }) { _ in 0 }
            #expect(result == .unconfirmed)
            #expect(await fake.commands == [.list,.list,.list])
        }
    }

    // spectra-scenario: cswap-management / Explicitly confirm risky operations
    @Test func cancellingCannotMutateAccounts() async throws {
        for action in [try CswapTool.purge.request([:]),
                       try CswapTool.importAccounts.request(["path":"/tmp/backup.cswap","force":"1"])] {
            let fake = ScriptedCswap([])
            let model = SwitcherModel { fake }
            var warned = false
            let result = await model.manage(action, expecting: [], confirm: { prompt in
                warned = !prompt.isEmpty
                return false
            }) { _ in
                Issue.record("cancelled action reached the CLI")
                return 0
            }
            #expect(warned)
            #expect(result == .cancelled)
            #expect(!model.status.isBusy)
            #expect(await fake.commands.isEmpty)
        }
    }

    @Test func canAddLoginWithoutAnyAccounts() async throws {
        let fake = ScriptedCswap([refreshed()])
        let model = SwitcherModel { fake }
        let request = try CswapTool.login.request(["browser":"0"])
        let result = await model.manage(request, expecting: [], confirm: { _ in false }) { launch in
            #expect(launch.arguments == ["login"])
            return 0
        }
        #expect(result == .completed)
        #expect(model.rows.count == 2)
        #expect(await fake.commands == [.list])
    }

    @Test func repeatedActivationCannotReplaceATerminal() async throws {
        let fake = ScriptedCswap([Self.expired, Self.expired, refreshed()])
        let model = SwitcherModel { fake }
        await model.refresh()
        let action = try request()
        let ids = model.rows.map(\.id)
        let gate = CswapGate()
        let first = Task {
            await model.manage(action, expecting: ids, confirm: { _ in true }) { _ in
                await gate.pause()
                return 1
            }
        }
        await gate.waitForArrival()
        let second = await model.manage(action, expecting: ids, confirm: { _ in true }) { _ in
            Issue.record("duplicate launch")
            return 0
        }
        #expect(second == .busy)
        await gate.resume()
        #expect(await first.value == .exit(1))
        #expect(await fake.commands == [.list,.list,.list])
    }
}
