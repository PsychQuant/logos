import Foundation
import Testing
@testable import LogosBar

@MainActor
@Suite struct ToolWorkspaceTests {
    private func space() -> ToolWorkspace {
        ToolWorkspace(switcher: SwitcherModel { ScriptedCswap([]) })
    }

    @Test func selectingOperationsResetsInputsAndSupportsSearch() {
        let ui = space()
        ui.query = "輪替"
        #expect(ui.matches.contains(.auto))
        ui.query = "IMPORT-USAGE"
        #expect(ui.matches == [.importUsage])
        ui.query = "重新登入"
        #expect(ui.matches == [.relogin])
        for term in ["上限", "threshold", "切換門檻", "共用上限", "每週上限"] {
            ui.query = term
            #expect(ui.matches.contains(.threshold))
        }
        ui.select(.importAccounts)
        ui.set("path", to: "/tmp/Old.cswap")
        ui.set("force", to: "1")
        ui.select(.relogin)
        #expect(ui.tool == .relogin)
        #expect(ui.values.isEmpty)
        #expect(ui.fields.contains { $0.id == "account" })
    }

    @Test func searchingCswapSyntaxAndAliasesFindsToolsWithoutExecutingInput() {
        let ui = space()
        for (term, tool) in [
            ("cswap threshold", CswapTool.threshold), ("cswap threshold 7 85", .threshold),
            ("cswap config get autoswitch.weeklyThreshold", .config),
            ("--weekly-threshold", .threshold), ("cswap ls", .list), ("cswap rm", .remove),
            ("cswap update", .upgrade), ("cswap --version", .version), ("cswap --help", .help)
        ] {
            ui.query = term
            #expect(ui.matches.contains(tool))
            #expect(ui.tool == .login && ui.values.isEmpty && !ui.busy)
        }
    }

    @Test func formDropsHiddenValuesAfterModeOrKeyChanges() throws {
        let ui = space()
        ui.select(.config)
        ui.set("mode", to: "set")
        ui.set("key", to: "autoswitch.threshold")
        ui.set("value", to: "80")
        #expect(try ui.request().arguments == ["config", "set", "autoswitch.threshold", "80"])
        ui.set("key", to: "run.shareHistory")
        #expect(ui.values["value"] == nil)
        ui.set("mode", to: "list")
        #expect(try ui.request().arguments == ["config"])
        ui.select(.export)
        ui.set("mode", to: "all")
        ui.set("path", to: "/tmp/Backup with spaces.cswap")
        #expect(try ui.request().arguments == ["export", "/tmp/Backup with spaces.cswap"])
    }

    // spectra-scenario: switcher-usage-limits / Open from an account
    @Test func accountActionsArePreselectedAndDoNotExecute() async throws {
        let fake = ScriptedCswap([.list()])
        let model = SwitcherModel { fake }
        await model.refresh()
        let account = try #require(model.rows.last?.account)
        let ui = ToolWorkspace(switcher: model)
        #expect(account.shortcuts.contains(.disable) && !account.shortcuts.contains(.enable))
        for tool in account.shortcuts where tool != .threshold {
            ui.selectShortcut(tool, account: account.id)
            #expect(ui.tool == tool)
            #expect(!ui.busy && ui.terminal == nil)
            #expect(ui.values["account"] == "7")
            switch tool {
            case .alias: ui.set("value", to: "lab")
            case .priority: ui.set("value", to: "30")
            case .swap: ui.set("otherAccount", to: "2")
            case .move: ui.set("slot", to: "5")
            case .map: ui.set("directory", to: "/tmp/demo")
            case .export: ui.set("path", to: "/tmp/demo.cswap")
            default: break
            }
            do {
                let request = try ui.request()
                #expect(request.requiredSlots.contains(7), "Incorrect account in \(tool.verb)")
            } catch {
                Issue.record("Shortcut \(tool.verb) did not prepare valid fields: \(ui.values.keys.sorted())")
            }
            if tool == .priority || tool == .alias {
                ui.set("mode", to: "unset")
                #expect(ui.values["account"] == "7")
                #expect((try? ui.request().arguments) == [tool.verb, "7", "--unset"])
            }
        }
        let changed = CswapIdentity(number: 7, email: account.id.email, organizationUuid: "another")
        ui.selectShortcut(.priority, account: changed)
        #expect(ui.validation != nil)
        #expect(ui.values["account"] == nil)
        #expect(await fake.commands == [.list])
    }

    @Test func disabledAccountShortcutRestoresInsteadOfDisablingAgain() async throws {
        let data = Data(#"{"schemaVersion":1,"activeAccountNumber":null,"accounts":[{"number":7,"email":"lab@example.org","organizationUuid":"g","active":false,"disabled":true}]}"#.utf8)
        let fake = ScriptedCswap([.reply(data)])
        let model = SwitcherModel { fake }
        await model.refresh()
        let account = try #require(model.rows.first?.account)
        #expect(account.shortcuts.contains(.enable) && !account.shortcuts.contains(.disable))
        let ui = ToolWorkspace(switcher: model)
        ui.selectShortcut(.enable, account: account.id)
        #expect(try ui.request().arguments == ["enable", "7"])
        ui.selectShortcut(.disable, account: account.id)
        #expect(ui.validation != nil)
        #expect(throws: ToolInputError.self) { try ui.request() }
        #expect(await fake.commands == [.list])
    }

    // spectra-scenario: switcher-usage-limits / Open from an account
    @Test func limitEditorBuildsValidatedSetAndResetRequests() async throws {
        let data = Data(#"{"schemaVersion":1,"settings":[{"key":"autoswitch.threshold","value":88.5,"isSet":true},{"key":"autoswitch.weeklyThreshold","value":95,"isSet":true}]}"#.utf8)
        let fake = ScriptedCswap([.list(), .reply(data)])
        let model = SwitcherModel { fake }
        await model.refresh()
        let ui = ToolWorkspace(switcher: model)
        let identity = try #require(model.rows.last?.id)
        ui.selectShortcut(.threshold, account: identity)
        await ui.loadLimits()
        #expect(ui.limitTarget == .account(identity))
        #expect(ui.values["value"] == "88.5")
        ui.set("value", to: "77")
        #expect(try ui.request().arguments == ["threshold", "7", "77"])
        ui.set("reset", to: "1")
        #expect(try ui.request().arguments == ["threshold", "7", "--unset"])
        ui.beginLimitEdit(.weekly)
        #expect(try ui.request().arguments == ["config","set","autoswitch.weeklyThreshold","95"])
        ui.set("value", to: "48")
        #expect(throws: ToolInputError.self) { try ui.request() }
        ui.set("reset", to: "1")
        #expect(try ui.request().arguments == ["config","unset","autoswitch.weeklyThreshold"])
        ui.beginLimitEdit(.common)
        #expect(try ui.request().arguments == ["config","set","autoswitch.threshold","88.5"])
        ui.set("reset", to: "1")
        #expect(try ui.request().arguments == ["config","unset","autoswitch.threshold"])
        ui.edit()
        #expect(try ui.request().arguments == ["threshold"])
        #expect(await fake.commands == [.list,.limitSettings])
    }

    @Test func quickLoginPreservesTheSelectedIdentityAndCanRetryManually() async throws {
        let fake = ScriptedCswap([.list(), .list(), .list()])
        let model = SwitcherModel { fake }
        await model.refresh()
        let identity = try #require(model.rows.last?.id)
        let ui = ToolWorkspace(switcher: model)
        ui.select(.relogin, account: identity)
        #expect(try ui.request().arguments == ["login", "7"])
        ui.set("browser", to: "1")
        #expect(try ui.request().arguments == ["login","7","--browser"])
        await ui.run(confirm: { _ in false }) { launch in
            #expect(ui.busy)
            #expect(launch.arguments == ["login","7","--browser"])
            ui.select(.purge)
            #expect(ui.tool == .relogin)
            return 1
        }
        #expect(ui.result == .exit(1))
        ui.edit()
        ui.set("browser", to: "0")
        #expect(try ui.request().arguments == ["login", "7"])
    }

    // spectra-scenario: cswap-login-recovery / Cancel while checking the account
    @Test func cancellingBeforeLoginDoesNotLaunchOrSwitch() async throws {
        let gate = CswapGate()
        let fake = ScriptedCswap([.list(), .list(gate: gate), .list()])
        let model = SwitcherModel { fake }
        await model.refresh()
        let ui = ToolWorkspace(switcher: model)
        ui.select(.relogin, account: try #require(model.rows.last?.id))
        ui.set("browser", to: "1")
        var starts = 0
        let task = Task {
            await ui.run(confirm: { _ in false }) { _ in
                starts += 1
                return 0
            }
        }
        await gate.waitForArrival()
        ui.interrupt()
        ui.interrupt()
        #expect(ui.busy && !model.canAct)
        await gate.resume()
        await task.value
        #expect(starts == 0)
        #expect(ui.result == .cancelled)
        #expect(model.canAct && !ui.busy)
        #expect(await fake.commands == [.list, .list])
        ui.edit()
        #expect(try ui.request().arguments == ["login", "7"])
    }

    @Test func cancellingOrClosingDoesNotLeakFormValues() async throws {
        let ui = space()
        ui.select(.importAccounts)
        ui.set("path", to: "/tmp/data.cswap")
        ui.set("force", to: "1")
        await ui.run(confirm: { _ in false }) { _ in
            Issue.record("Cancelled command started")
            return 0
        }
        #expect(!ui.busy)
        #expect(ui.result == nil)
        ui.reset()
        #expect(ui.values.isEmpty)
        #expect(ui.tool == .login)
    }

    @Test func invalidFormStaysEditableWithoutCallingTheCLI() async {
        let ui = space()
        ui.select(.relogin)
        await ui.run(confirm: { _ in true }) { _ in
            Issue.record("Invalid command started")
            return 0
        }
        #expect(ui.validation != nil)
        #expect(!ui.busy)
        #expect(ui.result == nil)
    }
}
