import Foundation
import Testing
@testable import LogosBar

@MainActor @Suite
struct LimitChangeTests {
    private func accounts(_ threshold: Double? = nil, org: String = "demo") -> ScriptedCswap.Step {
        let field = threshold.map { "\"threshold\":\($0)," } ?? ""
        return .reply(Data("""
        {"schemaVersion":1,"activeAccountNumber":null,"accounts":[
          {"number":7,"email":"team@example.org","organizationUuid":"\(org)",\(field)"active":false}
        ]}
        """.utf8))
    }

    private func config(_ common: Double = 90, weekly: Double? = nil, custom: Bool = false) -> ScriptedCswap.Step {
        let value = weekly.map { String($0) } ?? "null"
        return .reply(Data("""
        {"schemaVersion":1,"settings":[
          {"key":"autoswitch.threshold","value":\(common),"isSet":\(custom)},
          {"key":"autoswitch.weeklyThreshold","value":\(value),"isSet":\(weekly != nil)}
        ]}
        """.utf8))
    }

    // spectra-scenario: switcher-usage-limits / Save and reset
    @Test func accountWriteRequiresTheSameIdentityAndValueOnReadback() async throws {
        for (step, expected) in [(accounts(82.5), ManagementResult.completed), (accounts(), .unconfirmed),
                                 (accounts(82.5, org: "different"), .unconfirmed), (.failure(.timedOut), .unconfirmed)] {
            let fake = ScriptedCswap([accounts(), accounts(), step])
            let model = SwitcherModel { fake }
            await model.refresh()
            let request = try CswapTool.threshold.request(["mode":"set","account":"7","value":"82.5"])
            var calls = 0
            let result = await model.manage(request, expecting: model.rows.map(\.id), confirm: { _ in true }) { command in
                calls += 1
                #expect(command.arguments == ["threshold","7","82.5"])
                return 0
            }
            #expect(result == expected)
            #expect(calls == 1)
            #expect(await fake.commands == [.list, .list, .list])
        }
    }

    // spectra-scenario: switcher-usage-limits / Save and reset
    @Test func globalSettingsAreVerifiedEvenWhenProcessReturnsSuccess() async throws {
        let examples: [(String, String?, ScriptedCswap.Step, ManagementResult)] = [
            ("autoswitch.threshold", "85", config(85,custom:true), .completed),
            ("autoswitch.threshold", "85", config(), .unconfirmed),
            ("autoswitch.threshold", nil, config(), .completed),
            ("autoswitch.threshold", nil, config(85,custom:true), .unconfirmed),
            ("autoswitch.weeklyThreshold", "95", config(weekly:95), .completed),
            ("autoswitch.weeklyThreshold", "95", config(weekly:94), .unconfirmed),
            ("autoswitch.weeklyThreshold", nil, config(), .completed),
            ("autoswitch.weeklyThreshold", nil, config(weekly:91), .unconfirmed),
            ("autoswitch.weeklyThreshold", nil, .failure(.timedOut), .unconfirmed),
        ]
        for (key, value, output, expected) in examples {
            let fake = ScriptedCswap([accounts(), output])
            let model = SwitcherModel { fake }
            var fields = ["mode":value == nil ? "unset" : "set","key":key]
            fields["value"] = value
            let request = try CswapTool.config.request(fields)
            var calls = 0
            let result = await model.manage(request, expecting: [], confirm: { _ in true }) { command in
                calls += 1
                #expect(command.arguments == ["config",value == nil ? "unset" : "set",key] + [value].compactMap { $0 })
                return 0
            }
            #expect(result == expected)
            #expect(calls == 1)
            #expect(await fake.commands == [.list, .limitSettings])
        }
    }

    // spectra-scenario: switcher-usage-limits / Reject unsafe changes
    @Test func staleThresholdMustNotBeOverwritten() async throws {
        for next in [accounts(90), accounts(80, org:"new"), accounts()] {
            let fake = ScriptedCswap([accounts(80), next, accounts(85)])
            let model = SwitcherModel { fake }
            await model.refresh()
            let request = try CswapTool.threshold.request(["mode":"set","account":"7","value":"85"])
            var calls = 0
            let result = await model.manage(request, expecting: model.rows.map(\.id), confirm: { _ in true }) { _ in
                calls += 1
                return 0
            }
            #expect(calls == 0)
            #expect(result != .completed)
            #expect(await fake.commands == [.list, .list])
        }
    }

    @Test func cancellationAndSecondSaveNeverReachTheWriter() async throws {
        let fake = ScriptedCswap([accounts(80), config(), config(), accounts(80), accounts()])
        let model = SwitcherModel { fake }
        await model.refresh()
        await model.refreshLimits()
        let initial = model.rows.map(\.id)
        let request = try CswapTool.threshold.request(["mode":"unset", "account":"7"])
        let cancelled = await model.manage(request, expecting: initial, confirm: { _ in false }) { _ in
            Issue.record("Cancelled write reached the CLI")
            return 0
        }
        #expect(cancelled == .cancelled)
        #expect(await fake.commands == [.list, .limitSettings])
        let gate = CswapGate()
        let first = Task {
            await model.manage(request, expecting: initial, confirm: { _ in true }) { command in
                #expect(command.arguments == ["threshold", "7", "--unset"])
                await gate.pause()
                return 0
            }
        }
        await gate.waitForArrival()
        let second = await model.manage(request, expecting: initial, confirm: { _ in true }) { _ in
            Issue.record("Duplicate write")
            return 0
        }
        #expect(second == .busy)
        await gate.resume()
        #expect(await first.value == .completed)
        #expect(model.rows.first?.account.threshold == .inherited)
        #expect(await fake.commands == [.list, .limitSettings, .limitSettings, .list, .list])
    }

    @Test func globalConflictOrReadFailureDoesNotOverwriteExternalChanges() async throws {
        for next in [config(85,custom:true), .failure(.timedOut)] {
            let fake = ScriptedCswap([accounts(), config(), next])
            let model = SwitcherModel { fake }
            await model.refresh()
            await model.refreshLimits()
            #expect(model.limits?.common == 90)
            let request = try CswapTool.config.request(["mode":"set", "key":"autoswitch.threshold", "value":"80"])
            let result = await model.manage(request, expecting: model.rows.map(\.id), confirm: { _ in true }) { _ in
                Issue.record("Stale shared threshold should never be overwritten")
                return 0
            }
            #expect(result == .limitsChanged)
            #expect(model.canAct)
            #expect(await fake.commands == [.list, .limitSettings, .limitSettings])
        }
    }

    @Test func invalidPercentAndFailedCommandNeverReportSuccess() async throws {
        for value in ["", "30", "100", "-1", "nan", "85 --force"] {
            #expect(throws: ToolInputError.self) {
                try CswapTool.threshold.request(["mode":"set", "account":"7", "value":value])
            }
            #expect(throws: ToolInputError.self) {
                try CswapTool.config.request(["mode":"set","key":"autoswitch.weeklyThreshold","value":value])
            }
        }
        let fake = ScriptedCswap([accounts(), config(weekly:95)])
        let model = SwitcherModel { fake }
        let request = try CswapTool.config.request(["mode":"set","key":"autoswitch.weeklyThreshold","value":"95"])
        let result = await model.manage(request, expecting: [], confirm: { _ in true }) { _ in 1 }
        #expect(result == .exit(1))
    }
}
