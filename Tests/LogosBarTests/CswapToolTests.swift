import Foundation
import Testing
@testable import LogosBar

@Suite struct CswapToolTests {
    @Test func allPublicCommandsHaveForms() throws {
        let verbs = """
        help list status switch add login add-token remove disable enable threshold priority
        run rc desktop map unmap alias swap move auto config unclaimed tokens export import
        import-usage tui watch menubar upgrade purge
        """.split(whereSeparator: \.isWhitespace).map(String.init)
        #expect(Set(CswapTool.allCases.map(\.verb)) == Set(verbs + ["--version"]))
        for tool in CswapTool.allCases {
            var values: [String: String] = [:]
            for field in tool.fields([:]) {
                switch field.kind {
                case .account: values[field.id] = field.id == "account" ? "4" : "7"
                case .openFile, .saveFile: values[field.id] = "/tmp/Work Files/backup"
                case .directory: values[field.id] = "/tmp"
                case .text where tool == .move: values[field.id] = "7"
                default: break
                }
            }
            let request = try tool.request(values)
            #expect(request.tool == tool)
            #expect(request.arguments.first == tool.verb)
        }
    }

    @Test func loginAndStoredAccount() throws {
        #expect(try CswapTool.login.request([:]).arguments == ["login"])
        #expect(try CswapTool.relogin.request(["account": "4"]).arguments == ["login", "4"])
        #expect(try CswapTool.login.request(["sso": "1"]).arguments == ["login", "--sso"])
        let signIn = try CswapTool.relogin.request(["account": "4", "browser": "1"])
        #expect(signIn.arguments == ["login", "4", "--browser"])
        #expect(signIn.requiredSlots == [4])
        #expect(signIn.destinationSlots.isEmpty)
        let link = try CswapTool.relogin.request(["account": "4", "browser": "0", "sso": "1"])
        #expect(link.arguments == ["login", "4", "--sso"])
        let add = try CswapTool.login.request(["email": "demo@example.org", "alias": "lab", "browser": "0"])
        #expect(add.arguments == ["login", "--email", "demo@example.org", "--alias", "lab"])
        #expect(add.requiredSlots.isEmpty)
        #expect(try CswapTool.addToken.request([:]).arguments == ["add-token"])
    }

    @Test func bothAccountNumbersAreChecked() throws {
        let swap = try CswapTool.swap.request(["account": "4", "otherAccount": "7"])
        #expect(swap.arguments == ["swap", "4", "7"])
        #expect(swap.requiredSlots == [4, 7])
        let move = try CswapTool.move.request(["account": "4", "slot": "07"])
        #expect(move.arguments == ["move", "4", "7"])
        #expect(move.requiredSlots == [4])
        #expect(move.destinationSlots == [7])
        #expect(try CswapTool.add.request(["slot": "3"]).destinationSlots == [3])
        #expect(try CswapTool.addToken.request(["slot": "3"]).destinationSlots == [3])
    }

    @Test func chooseListSetOrUnset() throws {
        for (tool, value) in [(CswapTool.alias, "lab"), (.threshold, "99.9"), (.priority, "1000")] {
            #expect(try tool.request([:]).arguments == [tool.verb])
            let set = try tool.request(["mode": "set", "account": "4", "value": value])
            #expect(set.arguments == [tool.verb, "4", value])
            #expect(set.requiredSlots == [4])
            let unset = try tool.request(["mode": "unset", "account": "4"])
            #expect(unset.arguments == [tool.verb, "4", "--unset"])
            #expect(unset.confirmation?.contains("#4") == true)
        }
    }

    @Test func strategiesAndPreview() throws {
        let preview = try CswapTool.auto.request([:])
        #expect(preview.arguments == ["auto", "--once", "--dry-run"])
        #expect(preview.confirmation == nil)
        let direct = try CswapTool.switchAccount.request(["account": "4", "force": "1"])
        #expect(direct.arguments == ["switch", "4", "--force"])
        #expect(direct.requiredSlots == [4])
        let best = try CswapTool.switchAccount.request(["mode": "best", "model": "Fable,Opus"])
        #expect(best.arguments == ["switch", "--strategy", "best", "--model", "Fable,Opus"])
        #expect(best.requiredSlots.isEmpty)
        #expect(try CswapTool.switchAccount.request(["mode": "next"]).arguments == ["switch"])
        let loop = try CswapTool.auto.request([
            "mode": "loop", "threshold": "40", "weeklyThreshold": "50", "interval": "15", "cooldown": "0",
            "strategy": "priority-consume-first", "includeApiKeys": "no", "json": "1",
        ])
        #expect(loop.arguments == [
            "auto", "--threshold", "40", "--weekly-threshold", "50", "--interval", "15",
            "--cooldown", "0", "--strategy", "priority-consume-first", "--no-include-api-key-accounts", "--json",
        ])
    }

    @Test func sessionArgumentsStaySeparate() throws {
        let run = try CswapTool.run.request([
            "account": "4", "directory": "/tmp/Project A", "history": "no", "requireSession": "1",
            "arguments": "--resume\ntext with spaces; $(echo hello)",
        ])
        #expect(run.arguments == [
            "run", "4", "--no-share-history", "--require-session", "--", "--resume", "text with spaces; $(echo hello)",
        ])
        #expect(run.directory?.path == "/tmp/Project A")
        let rc = try CswapTool.rc.request([
            "mode": "mapped", "name": "My Mac", "directory": "/tmp", "worktree": "1",
            "arguments": "--capacity\n4",
        ])
        #expect(rc.arguments == ["rc", "--name", "My Mac", "--worktree", "--", "--capacity", "4"])
        #expect(rc.requiredSlots.isEmpty)
        #expect(try CswapTool.map.request(["mode": "set", "account": "7", "directory": "/tmp/Project A"]).arguments
            == ["map", "7", "/tmp/Project A"])
    }

    @Test func serviceAndConfigDefaults() throws {
        #expect(try CswapTool.menubar.request([:]).arguments == ["menubar", "--service-status"])
        let install = try CswapTool.menubar.request(["mode": "install", "autoSwitch": "yes"])
        #expect(install.arguments == ["menubar", "--install-service", "--auto-switch"])
        #expect(try CswapTool.config.request([:]).arguments == ["config"])
        let config = try CswapTool.config.request(["mode": "set", "key": "autoswitch.threshold", "value": "85"])
        #expect(config.arguments == ["config", "set", "autoswitch.threshold", "85"])
        let get = try CswapTool.config.request(["mode": "get", "key": "ui.theme", "json": "1"])
        #expect(get.arguments == ["config", "get", "ui.theme", "--json"])
        #expect(get.confirmation == nil)
    }

    @Test func configOffersAllV1SettingsAndValidatesEachChoice() throws {
        let settings = [
            "autoswitch.threshold": "99.9", "autoswitch.weeklyThreshold": "50",
            "autoswitch.intervalSeconds": "3600", "autoswitch.cooldownSeconds": "86400",
            "autoswitch.hysteresisPct": "50", "autoswitch.strategy": "weekly-first",
            "autoswitch.includeApiKeyAccounts": "false", "autoswitch.unhealthyTicks": "100",
            "autoswitch.model": "Opus,Sonnet", "claude.disableAccountDialog": "true", "ui.theme": "light",
            "ui.orgTag": "on", "run.shareHistory": "false", "updates.check": "false",
            "usage.headerProbe": "true", "usage.fableProbe": "false", "usage.requestLog": "true",
        ]
        let field = try #require(CswapTool.config.fields(["mode": "set"]).first { $0.id == "key" })
        guard case .choice(let options) = field.kind else { Issue.record("缺少設定項目選單"); return }
        #expect(Set(options.map(\.id)) == Set(settings.keys))
        for (key, value) in settings {
            let result = try CswapTool.config.request(["mode": "set", "key": key, "value": value])
            #expect(result.arguments == ["config", "set", key, value])
            #expect(result.confirmation != nil)
        }
    }

    @Test func dynamicOptionsCannotCarryFlagsToAnotherAction() throws {
        let tool = CswapTool.menubar
        #expect(tool.fields(["mode": "install"]).contains { $0.id == "autoSwitch" })
        #expect(!tool.fields(["mode": "uninstall"]).contains { $0.id == "autoSwitch" })
        #expect(throws: ToolInputError.self) { try tool.request(["mode": "uninstall", "autoSwitch": "yes"]) }
        #expect(try tool.request(["mode": "start", "autoSwitch": "no"]).arguments == ["menubar", "--no-auto-switch"])
        #expect(try CswapTool.list.request(["tokenStatus": "1", "usableFirst": "1"]).arguments == [
            "list", "--usable-first", "--token-status",
        ])
        #expect(try CswapTool.tokens.request(["hours": "192", "limit": "0", "json": "1"]).arguments == [
            "tokens", "--hours", "192", "--limit", "0", "--json",
        ])
    }

    @Test(arguments: ["--setup-token", "--access-token", "--api_key", "--password", "CLAUDE_CODE_OAUTH_TOKEN=x"])
    func credentialArgumentsStayOutOfTheProcessList(_ flag: String) {
        do {
            _ = try CswapTool.run.request(["account": "4", "arguments": flag + "\nexample-credential"])
            Issue.record("不應接受含憑證的參數")
        } catch {
            #expect(!error.localizedDescription.contains("example-credential"))
        }
    }

    @Test func singleAccountExportAndUsageImport() throws {
        let path = "/tmp/My files/export data"
        let export = try CswapTool.export.request(["account": "4", "path": path, "full": "1"])
        #expect(export.arguments == ["export", path, "--account", "4", "--full"])
        #expect(export.requiredSlots == [4])
        #expect(try CswapTool.importUsage.request(["path": path, "hold": "0"]).arguments ==
            ["import-usage", path, "--hold", "0"])
    }

    // spectra-scenario: cswap-management / Click a link in the interaction / what a click opens
    @Test(arguments: [
        ("https://example.org/", true), ("http://example.org/", false), ("https://", false),
        ("https://user:secret@example.org", false), ("javascript:void(0)", false), ("file:///tmp/example", false)
    ])
    @MainActor func aClickOpensOnlyAPlainWebAddress(link: String, opens: Bool) {
        #expect((CswapTerminal.webLink(link) != nil) == opens)
    }

    // spectra-scenario: cswap-switcher / Leaving the choice to cswap / choices without an account
    @Test(arguments: [("next", ["switch"], "下一個帳號"),
                      ("best", ["switch", "--strategy", "best"], "剩餘額度最多的帳號"),
                      ("next-available", ["switch", "--strategy", "next-available"], "下一個可用帳號")])
    func aChoiceWithoutAnAccountSaysThatCswapPicksIt(mode: String, arguments: [String], choice: String) throws {
        let request = try CswapTool.switchAccount.request(["mode": mode])
        #expect(request.arguments == arguments && request.requiredSlots.isEmpty)
        let question = try #require(request.confirmation)
        #expect(question.contains("由 cswap 挑選") && question.contains(choice))
        #expect(question.contains("所有使用預設登入的工具都會受影響"))
    }

    // spectra-scenario: cswap-management / A key among the arguments for claude / what looks like a key
    @Test(arguments: [("--model", true), ("--api-key", false), ("sk-ant-example", false),
                      ("password=example", false), ("Authorization: Bearer example", false)])
    func textForClaudeThatLooksLikeAKeyIsRefused(text: String, isAccepted: Bool) {
        for tool in [CswapTool.run, .rc] {
            let request = try? tool.request(["account": "7", "arguments": text])
            #expect((request != nil) == isAccepted)
            #expect(request.map { $0.arguments.contains(text) } ?? true)
        }
    }

    @Test(arguments: [
        (CswapTool.purge, [:]), (.importAccounts, ["path": "/tmp/demo", "force": "1"]),
        (.export, ["mode": "all", "path": "/tmp/demo"]), (.remove, ["account": "4"]),
        (.disable, ["account": "4"]), (.enable, ["account": "4"]), (.switchAccount, ["account": "4"]),
        (.unclaimed, ["mode": "purge", "entry": "abc"]), (.desktop, ["mode": "delete", "account": "4"]),
        (.unmap, ["directory": "/tmp/demo"]), (.addToken, ["slot": "4"]), (.add, ["slot": "4"]),
        (.auto, ["mode": "once"]), (.auto, ["mode": "loop"]), (.menubar, ["mode": "start"]),
        (.menubar, ["mode": "install"]), (.menubar, ["mode": "uninstall"]), (.upgrade, [:]),
        (.config, ["mode": "unset", "key": "ui.theme"]), (.move, ["account": "4", "slot": "7"]),
        (.swap, ["account": "4", "otherAccount": "7"]),
    ])
    func sensitiveOperationsNeedConfirmation(tool: CswapTool, values: [String: String]) throws {
        let request = try tool.request(values)
        let prompt = try #require(request.confirmation)
        #expect(!prompt.isEmpty)
        for number in request.requiredSlots + request.destinationSlots {
            #expect(prompt.contains("#\(number)"))
        }
        if let path = values["path"] { #expect(prompt.contains(path)) }
    }

    @Test(arguments: [
        (CswapTool.relogin, [:]), (.relogin, ["account": "0"]), (.relogin, ["account": "--force"]),
        (.relogin, ["account": "4", "email": "wrong@example.org"]), (.login, ["browser": "true"]),
        (.login, ["email": "nobody"]), (.add, ["slot": "-1"]), (.add, ["alias": "47"]),
        (.add, ["alias": "--force"]), (.addToken, ["token": "example"]), (.addToken, ["password": "example"]),
        (.remove, ["account": "4\u{0}"]), (.list, ["tokenStatus": "1", "json": "1"]),
        (.threshold, ["mode": "set", "account": "4", "value": "39.9"]),
        (.priority, ["mode": "set", "account": "4", "value": "1001"]),
        (.threshold, ["mode": "set", "account": "4", "value": "nan"]),
        (.priority, ["mode": "set", "account": "4", "value": "2.5"]),
        (.swap, ["account": "4", "otherAccount": "4"]), (.move, ["account": "7", "slot": "7"]),
        (.importAccounts, ["path": "--force"]), (.export, ["mode": "all", "path": "relative"]),
        (.auto, ["mode": "unknown"]), (.auto, ["weeklyThreshold": "49.9"]), (.auto, ["cooldown": "inf"]),
        (.auto, ["interval": "14"]), (.switchAccount, ["mode": "best", "force": "1"]),
        (.menubar, ["mode": "status", "autoSwitch": "yes"]), (.unclaimed, ["mode": "purge", "entry": "--debug"]),
        (.config, ["mode": "set", "key": "autoswitch.unhealthyTicks", "value": "1.5"]),
        (.config, ["mode": "set", "key": "ui.theme", "value": "unknown"]), (.config, ["mode": "get", "key": "key"]),
        (.tokens, ["hours": "193"]), (.tokens, ["limit": "-1"]), (.importUsage, ["path": "/tmp/test", "hold": "-1"]),
        (.run, ["mode": "mapped"]), (.help, ["arguments": "--debug"]),
        (.rc, ["account": "7", "arguments": "--api-key\nsecret"]), (.run, ["account": "7", "arguments": "sk-ant-test"]),
    ])
    func invalidInputNeverBecomesACommand(tool: CswapTool, values: [String: String]) {
        #expect(throws: ToolInputError.self) { try tool.request(values) }
    }
}
