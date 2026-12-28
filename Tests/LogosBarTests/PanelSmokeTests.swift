import Carbon.HIToolbox
import SwiftUI
import Testing
@testable import LogosBar

/// Opt in only on a Mac with a window server. Exercise SwiftUI's actual controls
/// without capturing the keyboard, registering shortcuts or running a real CLI.
@MainActor
@Suite(.serialized, .enabled(if: ProcessInfo.processInfo.environment["LOGOS_SWITCH_UI"] == "1"))
struct PanelSmokeTests {
    private static let application: NSApplication = {
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)
        // Schedule the event loop outside the main dispatch queue. SwiftPM
        // ends this isolated test process when the suite has finished.
        RunLoop.main.perform { MainActor.assumeIsolated { NSApp.run() } }
        return app
    }()

    // spectra-scenario: cswap-switcher / Opening without a workspace / each opening reads the accounts once
    @Test func cswapRunsOnlyOnceThePanelIsOpened() async throws {
        _ = Self.application
        let fake = ScriptedCswap([.list(), .list(), .list()])
        let entrances = FakeEntrances()
        let login = SharedLogin(model: SwitcherModel { fake }, entrances: entrances.entrances,
                                standalone: StandaloneSwitcher(apps: .none), showsIcon: true, sessions: { 0 })
        let panel = login.controller.panel
        try #require(!panel.canBecomeKey)
        panel.alphaValue = 0
        panel.ignoresMouseEvents = true
        defer { panel.orderOut(nil) }
        #expect(await fake.commands.isEmpty)
        login.openPanel()
        try await wait { panel.isVisible && login.controller.model.canAct }
        #expect(await fake.commands == [.list])
        // Opening it again from Logos keeps the search. The icon and the shortcut close it.
        login.controller.model.query = "#7"
        login.openPanel()
        #expect(panel.isVisible && login.controller.model.query == "#7")
        #expect(entrances.openings.count == 2)
        for (reads, open) in zip(2..., entrances.openings) {
            open()
            #expect(!panel.isVisible)
            open()
            #expect(panel.isVisible)
            try await wait { await fake.commands.count == reads && login.controller.model.canAct }
        }
        #expect(await fake.commands == [.list, .list, .list])
        panel.performClose(nil)
        #expect(!panel.isVisible)
    }

    @Test func theManagementWindowComesBackWithItsFormIntact() async throws {
        _ = Self.application
        let fake = ScriptedCswap([.list()])
        let model = SwitcherModel { fake }
        await model.refresh()
        let controller = MenuBarController(model: model)
        let tools = controller.tools
        let window = tools.window
        try #require(!window.canBecomeKey)
        window.alphaValue = 0
        window.ignoresMouseEvents = true
        defer { window.orderOut(nil) }
        controller.showManagement()
        tools.prepare(try #require(model.rows.last?.id))
        tools.workspace.set("alias", to: "work")
        window.miniaturize(nil)
        try await wait { window.isMiniaturized }
        controller.showManagement()
        try await wait { !window.isMiniaturized && window.isVisible }
        #expect(controller.tools === tools)
        #expect(try tools.workspace.request().arguments == ["login", "7", "--alias", "work"])
        #expect(!tools.workspace.busy && tools.workspace.terminal == nil)
        #expect(await fake.commands == [.list])
    }

    // spectra-scenario: cswap-switcher / Quitting during an operation / what holds quitting back
    @Test func quittingShowsTheRunningLoginWithoutRunningItTwice() async throws {
        _ = Self.application
        let fake = try FakeCswap(script: #"""
            printf '%s\n' "$*" >> "$0.events"
            case "$*" in
              'list --json')
                printf '{"schemaVersion":1,"activeAccountNumber":null,"accounts":[{"number":4,"email":"demo@example.org","organizationUuid":"demo","active":false,"usageStatus":"relogin_required"}]}\n' ;;
              'login 4')
                echo waiting
                touch "$0.waiting"
                read -r input ;;
              *) exit 9 ;;
            esac
            """#)
        let model = SwitcherModel { CswapClient(executable: fake.executable) }
        await model.refresh()
        let login = SharedLogin(model: model, entrances: .none, standalone: StandaloneSwitcher(apps: .none),
                                showsIcon: true, sessions: { 0 })
        let controller = login.controller
        let tools = controller.tools
        let ui = tools.workspace
        for surface in [controller.panel, tools.window] {
            try #require(!surface.canBecomeKey)
            surface.alphaValue = 0
            surface.ignoresMouseEvents = true
        }
        defer { ui.interrupt(); tools.window.orderOut(nil); controller.panel.orderOut(nil) }
        tools.prepare(try #require(model.rows.first?.id))
        tools.run()
        try await wait { FileManager.default.fileExists(atPath: fake.executable.path + ".waiting") }
        let terminal = try #require(ui.terminal)
        #expect(login.operation == .command)
        #expect(!login.letsLogosQuit() && !login.letsLogosQuit())
        try await wait { tools.window.isVisible && tools.window.attachedSheet != nil }
        #expect(ui.terminal === terminal && terminal.isRunning)
        #expect(!controller.panel.isVisible)
        ui.interrupt()
        try await wait { ui.result == .cancelled }
        #expect(login.operation == nil)
        #expect(try String(contentsOf: fake.executable.appendingPathExtension("events"), encoding: .utf8)
                == "list --json\nlist --json\nlogin 4\nlist --json\n")
    }

    // spectra-scenario: cswap-switcher / Quitting during an operation / what holds quitting back
    // spectra-scenario: cswap-switcher / The operation ends while its question is shown / a command that has ended meanwhile
    @Test func theQuestionGoesAwayWithTheCommandItIsAbout() async throws {
        _ = Self.application
        let fake = try FakeCswap(script: #"""
            case "$*" in
              status) touch "$0.waiting"; n=0; while [ ! -e "$0.go" ] && [ $n -lt 200 ]; do sleep 0.05; n=$((n+1)); done ;;
              *) n=0; while [ ! -e "$0.read" ] && [ $n -lt 200 ]; do sleep 0.05; n=$((n+1)); done
                 printf '{"schemaVersion":1,"activeAccountNumber":null,"accounts":[]}\n' ;;
            esac
            """#)
        let login = SharedLogin(
            model: SwitcherModel { CswapClient(executable: fake.executable) }, entrances: .none,
            standalone: StandaloneSwitcher(apps: .none), showsIcon: true, sessions: { 0 })
        let tools = login.controller.tools
        try #require(!tools.window.canBecomeKey)
        tools.window.alphaValue = 0
        tools.window.ignoresMouseEvents = true
        func create(_ name: String) {
            FileManager.default.createFile(atPath: fake.executable.path + name, contents: nil)
        }
        defer {
            // Also when the test fails halfway.
            create(".go")
            create(".read")
            tools.window.orderOut(nil)
        }
        login.controller.showManagement()
        tools.workspace.select(.status)
        tools.run()
        tools.window.orderOut(nil)
        try await wait { FileManager.default.fileExists(atPath: fake.executable.path + ".waiting") }
        #expect(!login.letsLogosQuit() && tools.window.isVisible)
        try await wait { tools.window.attachedSheet != nil }
        // Until the question is gone, macOS must still pass a request to quit on to Logos.
        #expect(tools.window.attachedSheet?.preventsApplicationTerminationWhenModal == false)
        create(".go")
        try await wait { login.operation == nil }
        // Reading the accounts again can take long, and there is nothing to interrupt any more.
        try await wait { tools.window.attachedSheet == nil }
        #expect(tools.workspace.busy && login.letsLogosQuit() && tools.window.attachedSheet == nil)
        #expect(tools.windowShouldClose(tools.window) && tools.window.attachedSheet == nil)
        create(".read")
        try await wait { !tools.workspace.busy }
        #expect(tools.workspace.result == .completed)
        #expect(tools.window.isVisible && login.letsLogosQuit())
    }

    /// A panel without accounts and the window it opens, both out of sight.
    private func withEmptyPanel(
        _ script: String, check: (SharedLogin, NSView) async throws -> Void
    ) async throws {
        try await wait { Self.application.isRunning }
        let fake = try FakeCswap(script: script)
        defer { withExtendedLifetime(fake) {} }
        let login = SharedLogin(
            model: SwitcherModel { CswapClient(executable: fake.executable) }, entrances: .none,
            standalone: StandaloneSwitcher(apps: .none), showsIcon: true, sessions: { 0 })
        let (panel, tools) = (login.controller.panel, login.controller.tools)
        for window in [panel, tools.window] {
            try #require(!window.canBecomeKey)
            window.alphaValue = 0
            window.ignoresMouseEvents = true
        }
        defer { tools.workspace.interrupt(); tools.window.orderOut(nil); panel.orderOut(nil) }
        login.openPanel()
        makeAccessible()
        let view = try #require(panel.contentView)
        try await check(login, view)
    }

    // spectra-scenario: cswap-management / The first login / another form was open
    @Test func aNewLoginOpensTheLoginFormAlsoWhenAnotherOneWasOpen() async throws {
        try await withEmptyPanel(#"printf '{"schemaVersion":1,"activeAccountNumber":null,"accounts":[]}\n'"#) { login, view in
            let tools = login.controller.tools
            tools.show(nil)
            tools.workspace.select(.version)
            try await press("switcher.newLogin", in: view)
            try await wait { tools.workspace.tool == .login }
            #expect(tools.window.isVisible && !login.controller.panel.isVisible)
            #expect(!tools.workspace.busy && tools.workspace.terminal == nil)
        }
    }

    // spectra-scenario: cswap-management / The first login / a command is running
    @Test func aNewLoginShowsTheCommandThatStillRuns() async throws {
        try await withEmptyPanel(#"""
            case "$*" in
              status) read -r input ;;
              *) printf '{"schemaVersion":1,"activeAccountNumber":null,"accounts":[]}\n' ;;
            esac
            """#) { login, view in
            let tools = login.controller.tools
            await login.controller.model.refresh()
            tools.workspace.select(.status)
            tools.run()
            try await wait { tools.workspace.terminal?.isRunning == true }
            let terminal = try #require(tools.workspace.terminal)
            tools.window.orderOut(nil)
            try await press("switcher.newLogin", in: view)
            try await wait { tools.window.isVisible }
            #expect(tools.workspace.tool == .status && tools.workspace.terminal === terminal && terminal.isRunning)
            terminal.interrupt()
            try await wait { !tools.workspace.busy }
        }
    }

    // spectra-scenario: cswap-management / The first login / the accounts are read again after a command
    @Test func aNewLoginOpensItsFormWhenTheAccountsHaveBeenRead() async throws {
        try await withEmptyPanel(#"""
            case "$*" in
              status) touch "$0.ran" ;;
              *) [ ! -e "$0.ran" ] || sleep 1
                 printf '{"schemaVersion":1,"activeAccountNumber":null,"accounts":[]}\n' ;;
            esac
            """#) { login, view in
            let tools = login.controller.tools
            await login.controller.model.refresh()
            try await wait { control("switcher.newLogin", in: view) != nil }
            tools.workspace.select(.status)
            tools.run()
            try await wait { tools.workspace.busy && !tools.workspace.isCommitted }
            tools.window.orderOut(nil)
            try await press("switcher.newLogin", in: view)
            #expect(tools.window.isVisible && tools.workspace.tool == .status)
            try await wait { tools.workspace.tool == .login }
            #expect(!tools.workspace.busy && tools.workspace.terminal == nil)
        }
    }

    /// SwiftUI creates its accessibility tree lazily. This asks only our own test process for
    /// its windows, without activating any of them.
    private func makeAccessible() {
        var windows: CFTypeRef?
        _ = AXUIElementCopyAttributeValue(
            AXUIElementCreateApplication(getpid()), kAXWindowsAttribute as CFString, &windows)
    }

    private func withPanel(_ model: SwitcherModel, workspace: ToolWorkspace? = nil,
                           context: PanelContext = PanelContext(),
                           shortcut: @escaping (CswapTool, CswapIdentity?) -> Void = { _,_ in },
                           manage: @escaping (CswapIdentity?) -> Void = { _ in },
                           check: (NSView) async throws -> Void) async throws {
        try await wait { Self.application.isRunning }

        let panel = SwitcherPanel(model: model)
        let view = NSHostingView(rootView: SwitcherView(workspace: workspace ?? ToolWorkspace(switcher: model),
                                                        context: context, shortcut: shortcut, manage: manage))
        panel.contentView = view
        panel.alphaValue = 0
        panel.ignoresMouseEvents = true
        panel.setContentSize(NSSize(width: 586, height: 634))
        panel.orderBack(nil)
        defer { panel.orderOut(nil) }
        try #require(!panel.canBecomeKey && !panel.isKeyWindow)
        makeAccessible()
        await model.refresh()
        try await wait { control("switcher.shortcutUnavailable", in: view) != nil }
        try await check(view)
        #expect(!panel.isKeyWindow)
    }

    @Test func panelHasLimitControlsAndAccountActions() async throws {
        let fake = ScriptedCswap([.list()])
        let model = SwitcherModel { fake }
        let workspace = ToolWorkspace(switcher: model)
        try await withPanel(model, workspace: workspace, shortcut: workspace.selectShortcut) { view in
            try await wait { control("switcher.switch.7", in: view) != nil }
            #expect(control("switcher.limits", in: view) != nil)
            #expect(control("switcher.actions.2", in: view) != nil)
            #expect(control("switcher.actions.7", in: view) != nil)
            try await press("switcher.limits", in: view)
            try await wait { workspace.tool == .threshold }
            #expect(await fake.commands == [.list])
        }
    }

    // spectra-scenario: switcher-usage-limits / Discover and use the limit editor
    @Test func nativeLimitEditorLoadsAndChangesOnlyTheChosenAccount() async throws {
        let fake = try FakeCswap(script: #"""
            set -eu
            printf '%s\n' "$*" >> "$0.events"
            case "$*" in
                "list --json")
                    field=''
                    if [ -e "$0.saved" ]; then field='"threshold":82.5,'; fi
                    printf '{"schemaVersion":1,"activeAccountNumber":null,"accounts":[{"number":7,"email":"team@example.org","organizationUuid":"g","active":false,%s"usageStatus":"ok","usage":{"sevenDay":{"pct":40}}}]}\n' "$field" ;;
                "config list --json")
                    echo '{"schemaVersion":1,"settings":[{"key":"autoswitch.threshold","value":90,"isSet":false},{"key":"autoswitch.weeklyThreshold","value":null,"isSet":false}]}' ;;
                "threshold 7 82.5") touch "$0.saved" ;;
                *) exit 12 ;;
            esac
            """#)
        let model = SwitcherModel { CswapClient(executable: fake.executable) }
        let ui = ToolWorkspace(switcher: model)
        try await withPanel(model, workspace: ui, shortcut: ui.selectShortcut) { entry in
            let tools = ToolWindowController(workspace: ui)
            let window = tools.window
            try #require(!window.canBecomeKey)
            window.alphaValue = 0
            window.ignoresMouseEvents = true
            window.orderBack(nil)
            defer { window.orderOut(nil) }
            let view = try #require(window.contentView)
            try await press("switcher.limits", in: entry)
            try await wait { control("limits.edit.7", in: view) != nil }
            #expect(control("limits.edit.common", in: view) != nil)
            #expect(control("limits.edit.weekly", in: view) != nil)
            #expect(control("limits.fiveHour.7", in: view) == nil)
            #expect(control("limits.weekly.7", in: view) != nil)
            #expect(model.limits?.common == 90)
            try await press("limits.edit.7", in: view)
            try await wait { control("limits.value", in: view) != nil }
            ui.set("value", to: "82.5")
            #expect(try ui.request().arguments == ["threshold", "7", "82.5"])
            try await press("limits.save", in: view)
            try await wait { window.attachedSheet?.defaultButtonCell != nil }
            let cancel = try #require(window.attachedSheet?.defaultButtonCell)
            cancel.performClick(nil)
            try await wait { !ui.busy }
            #expect(!FileManager.default.fileExists(atPath: fake.executable.path + ".saved"))
            try await press("limits.save", in: view)
            try await wait { window.attachedSheet?.defaultButtonCell != nil }
            let agree = try #require(button("確認執行", in: window.attachedSheet?.contentView))
            agree.performClick(nil)
            try await wait { ui.result != nil }
            #expect(ui.result == .completed)
            #expect(model.rows.first?.account.threshold == .custom(82.5))
            #expect(ui.terminal == nil)
            let calls = try String(contentsOf: fake.executable.appendingPathExtension("events"), encoding: .utf8)
            #expect(calls.split(separator:"\n").filter { $0 == "threshold 7 82.5" }.count == 1)
            #expect(!calls.contains("switch ") && !calls.contains("auto "))
        }
    }

    @Test func accountShortcutExplainsWeeklyPrecedenceAndProtectsBusyForm() async throws {
        _ = Self.application
        let data = Data(#"{"schemaVersion":1,"activeAccountNumber":null,"accounts":[{"number":7,"email":"team@example.org","organizationUuid":"g","active":false,"threshold":80,"usageStatus":"ok","usage":{"sevenDay":{"pct":40}}}]}"#.utf8)
        let limits = Data(#"{"schemaVersion":1,"settings":[{"key":"autoswitch.threshold","value":90,"isSet":false},{"key":"autoswitch.weeklyThreshold","value":95,"isSet":true}]}"#.utf8)
        let fake = ScriptedCswap([.reply(data), .reply(limits)])
        let model = SwitcherModel { fake }
        let controller = MenuBarController(model: model)
        let tools = controller.tools
        let ui = tools.workspace
        let window = tools.window
        try #require(!window.canBecomeKey && !controller.panel.canBecomeKey)
        window.alphaValue = 0
        window.ignoresMouseEvents = true
        defer { window.orderOut(nil) }
        try await withPanel(model, workspace: ui) { _ in
            let account = try #require(model.rows.first?.id)
            controller.showShortcut(.threshold, account: account)
            let view = try #require(window.contentView)
            try await wait { control("limits.value", in: view) != nil }
            #expect(control("limits.weeklyOverrideNotice", in: view) != nil)
            #expect(ui.limitTarget == .account(account))
            #expect(ui.values["value"] == "80")
            let gate = CswapGate()
            let task = Task { await ui.run(confirm: { _ in
                await gate.pause()
                return false
            }) { _ in Issue.record("Cancelled command should not start"); return 0 } }
            await gate.waitForArrival()
            controller.showShortcut(.alias, account: account)
            #expect(ui.tool == .threshold && ui.busy)
            await gate.resume()
            await task.value
            #expect(ui.result == nil)
            #expect(await fake.commands == [.list, .limitSettings])
            try await press("limits.cancel", in: view)
            try await press("limits.rotation", in: view)
            try await wait { ui.tool == .auto }
            #expect(try ui.request().arguments == ["auto", "--once", "--dry-run"])
            #expect(!ui.busy && ui.terminal == nil)
        }
    }

    // spectra-scenario: cswap-switcher / The usage could not be read / what stays unknown
    @Test(arguments: [
        ("ok", "{}", nil), ("ok", #"{"sevenDay":{"pct":null}}"#, nil),
        ("ok", #"{"sevenDay":{"pct":44},"rejected":{"retryAfterS":60}}"#, "44% 已用"),
        ("unavailable", #"{"sevenDay":{"pct":44}}"#, nil)
    ] as [(String, String, String?)])
    func anUnknownReadingSaysSo(status: String, usage: String, week: String?) async throws {
        let list = #"{"schemaVersion":1,"activeAccountNumber":null,"accounts":[{"number":5,"email":"ops@example.org","organizationUuid":"","active":false,"usageStatus":"\#(status)","usage":\#(usage)}]}"#
        let fake = ScriptedCswap([.reply(Data(list.utf8))])
        try await withPanel(SwitcherModel { fake }) { view in
            try await wait { control("quota.5.fiveHour", in: view) != nil }
            for (name, reading) in [("fiveHour", nil), ("sevenDay", week)] {
                let meter = text(of: "quota.5.\(name)", in: view).replacingOccurrences(of: "重置時間未知", with: "")
                #expect(meter.contains(reading ?? "未知") && meter.contains("%") == (reading != nil))
            }
        }
    }

    // spectra-scenario: cswap-switcher / Opening without a workspace / keys in the panel
    @Test func theKeyboardMovesBetweenAccountsAndClosesThePanel() async throws {
        let fake = ScriptedCswap([.list()])
        let model = SwitcherModel { fake }
        try await withPanel(model) { view in
            let panel = try #require(view.window as? SwitcherPanel)
            @MainActor func press(_ key: Int) throws {
                panel.sendEvent(try #require(NSEvent.keyEvent(
                    with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: panel.windowNumber,
                    context: nil, characters: "", charactersIgnoringModifiers: "", isARepeat: false, keyCode: UInt16(key))))
            }
            try press(kVK_DownArrow)
            #expect(model.focusedAccount?.number == 7)
            try press(kVK_UpArrow)
            #expect(model.focusedAccount?.number == 7 && panel.isVisible)
            try press(kVK_Escape)
            #expect(!panel.isVisible)
            panel.orderBack(nil)
            panel.performClose(nil)
            #expect(!panel.isVisible)
            #expect(await fake.commands == [.list])
        }
    }

    // spectra-scenario: cswap-management / Complete the form / the accounts arrive while a form is open
    @Test func aFormThatWasOpenBeforeTheFirstListGetsItsAccounts() async throws {
        try await wait { Self.application.isRunning }
        let gate = CswapGate()
        let fake = ScriptedCswap([.list(gate: gate)])
        let model = SwitcherModel { fake }
        let tools = ToolWindowController(workspace: ToolWorkspace(switcher: model))
        try #require(!tools.window.canBecomeKey)
        tools.window.alphaValue = 0
        tools.window.ignoresMouseEvents = true
        defer { tools.window.orderOut(nil) }
        let reading = Task { await model.refresh() }
        await gate.waitForArrival()
        tools.show(nil)
        tools.workspace.select(.remove)
        try await wait { choice(in: tools.window.contentView) == "選擇帳號" }
        await gate.resume()
        await reading.value
        for number in ["2", "7"] {
            tools.workspace.set("account", to: number)
            try await wait { choice(in: tools.window.contentView)?.contains("#\(number)") == true }
        }
        #expect(tools.workspace.tool == .remove)
    }

    // spectra-scenario: cswap-switcher / Quitting during an operation / what holds quitting back
    // spectra-scenario: cswap-switcher / Opening without a workspace / the panel is opened while a command asks
    @Test func aRefusedCommandLeavesTheAccountsRead() async throws {
        let log = FileManager.default.temporaryDirectory.appending(path: "logos-refused-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: log) }
        func commands() throws -> [Substring] { try String(contentsOf: log, encoding: .utf8).split(separator: "\n") }
        try await withEmptyPanel(#"""
            printf '%s\n' "$*" >> '\#(log.path)'
            printf '{"schemaVersion":1,"activeAccountNumber":null,"accounts":[]}\n'
            """#) { login, view in
            let (model, tools) = (login.controller.model, login.controller.tools)
            await model.refresh()
            try await wait { control("switcher.newLogin", in: view) != nil }
            login.controller.showManagement()
            tools.workspace.select(.purge)
            tools.run()
            try await wait { tools.window.attachedSheet != nil }
            let question = try #require(tools.window.attachedSheet)
            #expect(login.letsLogosQuit() && !question.preventsApplicationTerminationWhenModal)
            let before = try commands()
            login.openPanel()
            // The panel asks for the accounts in a task, which comes before this one.
            await Task { @MainActor in }.value
            #expect(try !model.refreshing && commands() == before && tools.window.attachedSheet === question)
            tools.window.endSheet(question, returnCode: .alertFirstButtonReturn)
            try await wait { try! commands() == before + ["list --json"] && !model.refreshing }
            #expect(!tools.workspace.busy && tools.workspace.terminal == nil)
        }
    }

    /// What the account picker shows, which is an account only when the picker offers it.
    private func choice(in view: NSView?) -> String? {
        if let picker = view as? NSPopUpButton { return picker.isEnabled ? picker.title : nil }
        return view?.subviews.lazy.compactMap { choice(in: $0) }.first
    }

    // spectra-scenario: cswap-switcher / A stale selection cannot target another account / the login has expired meanwhile
    @Test func anAccountThatHasExpiredMeanwhileOffersANewLogin() async throws {
        let list = String(decoding: CswapFixtures.list(), as: UTF8.self)
        let last = try #require(list.range(of: "unavailable", options: .backwards))
        let expired = Data(list.replacingCharacters(in: last, with: "relogin_required").utf8)
        let fake = ScriptedCswap([.list(), .reply(expired)])
        try await withPanel(SwitcherModel { fake }) { view in
            try await press("switcher.switch.7", in: view)
            try await wait { control("switcher.relogin.7", in: view) != nil }
            #expect(control("switcher.switch.7", in: view) == nil)
            #expect(await fake.commands == [.list, .list])
        }
    }

    // spectra-scenario: cswap-switcher / Weekly-only account
    // spectra-scenario: cswap-switcher / Login is required
    @Test func metersOnlyAppearForApplicableWindows() async throws {
        let data = Data("""
        {"schemaVersion":1,"activeAccountNumber":1,"accounts":[
          {"number":1,"email":"lab@example.org","organizationUuid":"","active":true,"usageStatus":"ok",
           "usage":{"sevenDay":{"pct":44},"scoped":[{"name":"Fable","pct":20}]}},
          {"number":2,"email":"team@example.org","organizationUuid":"","active":false,"usageStatus":"ok",
           "usage":{"fiveHour":{"pct":0},"sevenDay":{"pct":44}}},
          {"number":4,"email":"art@example.org","organizationUuid":"","active":false,
           "usageStatus":"relogin_required","lastGoodUsage":{"sevenDay":{"pct":44}}}
        ]}
        """.utf8)
        let fake = ScriptedCswap([.reply(data)])
        let model = SwitcherModel { fake }
        var routes: [CswapIdentity?] = []
        try await withPanel(model, manage: { routes.append($0) }) { view in
            try await wait { control("quota.2.fiveHour", in: view) != nil }
            #expect(control("quota.1.fiveHour", in: view) == nil)
            #expect(text(of: "quota.1.sevenDay", in: view).contains("44% 已用"))
            #expect(text(of: "quota.1.model.Fable", in: view).contains("20% 已用"))
            #expect(text(of: "quota.2.fiveHour", in: view).contains("0% 已用"))
            #expect(control("quota.4.relogin", in: view) != nil)
            #expect(control("quota.4.fiveHour", in: view) == nil)
            #expect(control("quota.4.sevenDay", in: view) == nil)
            #expect(control("switcher.switch.4", in: view) == nil)
            try await press("switcher.relogin.4", in: view)
            try await wait { routes.count == 1 }
            #expect(routes.first.flatMap { $0 }?.number == 4)
            try await press("switcher.manage", in: view)
            try await wait { routes.count == 2 }
            #expect(routes[1] == nil)
            #expect(await fake.commands == [.list])
        }
    }

    // spectra-scenario: cswap-switcher / Unavailable shortcut / another app has the shortcut
    @Test func theIconOpensThePanelWhenAnotherAppHasTheShortcut() async throws {
        try await wait { Self.application.isRunning }
        let fake = ScriptedCswap([.list()])
        let entrances = FakeEntrances()
        entrances.isShortcutTaken = true
        let login = SharedLogin(model: SwitcherModel { fake }, entrances: entrances.entrances,
                                standalone: StandaloneSwitcher(apps: .none), showsIcon: true, sessions: { 0 })
        let panel = login.controller.panel
        panel.alphaValue = 0
        panel.ignoresMouseEvents = true
        defer { panel.orderOut(nil) }
        #expect(entrances.icon != nil && entrances.openings.count == 1)
        let press = try #require(entrances.openings.first)
        press()
        #expect(panel.isVisible)
        makeAccessible()
        let view = try #require(panel.contentView)
        try await wait { control("switcher.switch.7", in: view) != nil }
        #expect(control("switcher.shortcutUnavailable", in: view) != nil)
    }

    @Test func everyControlWorksWithoutTheShortcut() async throws {
        let fake = ScriptedCswap([.list(), .list(), .suggestion, .list(), .success, .list(7)])
        let model = SwitcherModel { fake }
        try await withPanel(model) { view in
            try await press("switcher.refresh", in: view)
            try await wait { await fake.commands.count == 2 && !model.refreshing }
            try await press("switcher.preview", in: view)
            try await wait { model.suggestion == .result(.suggested(7)) }
            try await press("switcher.showSuggestion", in: view)
            try await wait { model.visibleRows.map(\.id.number) == [7] }
            #expect(model.active?.id.number == 2)
            #expect(await fake.commands == [.list, .list, .preview])
            try await press("switcher.switch.7", in: view)
            try await wait { model.status == .confirmed }
            #expect(model.active?.id.number == 7)
            #expect(await fake.commands == [.list, .list, .preview, .list, .switchAccount(7), .list])
        }
    }

    // spectra-scenario: cswap-switcher / cswap is missing / installed while the panel is open
    @Test func explainsHowToInstallCswapAndGoesOnOnceItIsThere() async throws {
        let fake = ScriptedCswap([.failure(.notFound), .list()])
        let model = SwitcherModel { fake }
        try await withPanel(model) { view in
            #expect(control("switcher.install", in: view) != nil)
            #expect(control("switcher.install.copy", in: view) != nil)
            #expect(control("switcher.install.link", in: view) != nil)
            #expect(control("switcher.switch.7", in: view) == nil)
            try await press("switcher.install.retry", in: view)
            try await wait { control("switcher.switch.7", in: view) != nil }
            #expect(control("switcher.install", in: view) == nil)
            #expect(await fake.commands == [.list, .list])
        }
    }

    @Test func otherProblemsDoNotAskToInstallCswap() async throws {
        let fake = ScriptedCswap([.failure(.timedOut)])
        let model = SwitcherModel { fake }
        try await withPanel(model) { view in
            #expect(model.problem == .timedOut)
            #expect(control("switcher.install", in: view) == nil)
        }
    }

    /// Counts like the store of Logos, which SwiftUI observes as well.
    @Observable @MainActor
    final class Sessions { var count = 2 }

    @Test func namesTheSessionsAndTheStandaloneApp() async throws {
        let model = SwitcherModel { ScriptedCswap([.list()]) }
        let sessions = Sessions()
        let context = PanelContext(sessions: { sessions.count })
        context.standaloneRuns = true
        func says(_ count: Int, in view: NSView) -> Bool {
            text(of: "switcher.sessions", in: view).contains("有 \(count) 個 session")
        }
        try await withPanel(model, context: context) { view in
            try await wait { says(2, in: view) }
            sessions.count = 1
            try await wait { says(1, in: view) }
            #expect(control("switcher.standalone", in: view) != nil)
            context.standaloneRuns = false
            try await wait { control("switcher.standalone", in: view) == nil }
        }
        try await withPanel(SwitcherModel { ScriptedCswap([.list()]) }) { view in
            #expect(control("switcher.sessions", in: view) == nil)
            #expect(control("switcher.standalone", in: view) == nil)
        }
    }

    private func wait(source: SourceLocation = #_sourceLocation, until condition: () async -> Bool) async throws {
        let end = ContinuousClock.now + .seconds(6)
        while !(await condition()) && ContinuousClock.now < end {
            try await Task.sleep(for: .milliseconds(20))
        }
        try #require(await condition(), sourceLocation: source)
    }

    private func press(_ identifier: String, in view: NSView) async throws {
        try await wait { control(identifier, in: view) != nil }
        let node = try #require(control(identifier, in: view))
        let pressed = node.accessibilityPerformPress?()
        try #require(pressed == true)
    }

    /// What VoiceOver reads.
    private func text(of identifier: String, in view: NSView) -> String {
        let node = control(identifier, in: view)
        return [node?.accessibilityLabel?(), node?.accessibilityValue?().map { "\($0)" }]
            .compactMap(\.self).joined(separator: " ")
    }

    private func button(_ title: String, in view: NSView?) -> NSButton? {
        guard let view else { return nil }
        if let button = view as? NSButton, button.title == title { return button }
        return view.subviews.lazy.compactMap { button(title, in: $0) }.first
    }

    // SwiftUI nodes implement the Objective-C accessors without necessarily
    // declaring NSAccessibilityProtocol conformance.
    private func control(_ identifier: String, in node: AnyObject, depth: Int = 0) -> AnyObject? {
        guard depth < 24 else { return nil }
        if node.accessibilityIdentifier?() == identifier { return node }
        for child in node.accessibilityChildren?() ?? [] {
            if let match = control(identifier, in: child as AnyObject, depth: depth + 1) { return match }
        }
        return nil
    }

    // spectra-scenario: cswap-management / Relogin an expired row
    // spectra-scenario: cswap-login-recovery / Select before launching
    @Test func quickLoginUsesEmbeddedTerminalAndReadsBackTheSameSlot() async throws {
        let fake = try FakeCswap(script: #"""
            set -eu
            printf '%s\n' "$*" >> "$0.events"
            case "$*" in
              "list --json")
                state=relogin_required
                if [ -e "$0.done" ]; then state=ok; fi
                printf '{"schemaVersion":1,"activeAccountNumber":null,"accounts":[{"number":4,"email":"demo@example.org","organizationUuid":"demo","active":false,"usageStatus":"%s"}]}\n' "$state" ;;
              "login 4")
                test -t 0 && test -t 1 && test "$TERM" = xterm-256color || exit 9
                touch "$0.done"
                echo 'demo complete' ;;
              *) exit 12 ;;
            esac
            """#)
        let model = SwitcherModel { CswapClient(executable: fake.executable) }
        var selected: CswapIdentity?
        try await withPanel(model, manage: { selected = $0 }) { view in
            try await press("switcher.relogin.4", in: view)
            try await wait { selected != nil }
            let controller = ToolWindowController(workspace: ToolWorkspace(switcher: model))
            let window = controller.window
            window.alphaValue = 0
            window.ignoresMouseEvents = true
            window.orderBack(nil)
            defer { window.orderOut(nil) }
            let account = try #require(selected)
            controller.prepare(account)
            let tools = try #require(window.contentView)
            try await wait { control("field.browser", in: tools) != nil }
            #expect(try controller.workspace.request().arguments == ["login", "4"])
            #expect(!controller.workspace.busy && controller.workspace.result == nil)
            #expect(try String(contentsOf: fake.executable.appendingPathExtension("events"), encoding: .utf8)
                    == "list --json\n")
            try await press("tools.run", in: tools)
            try await wait { controller.workspace.result != nil }
            #expect(controller.workspace.result == .loginVerified)
            #expect(controller.workspace.terminal == nil)
            #expect(model.active == nil)
            #expect(model.rows.first?.account.usageStatus == "ok")
            try await wait { control("switcher.switch.4", in: view) != nil }
            #expect(control("switcher.relogin.4", in: view) == nil)
            #expect(try String(contentsOf: fake.executable.appendingPathExtension("events"), encoding: .utf8)
                    == "list --json\nlist --json\nlogin 4\nlist --json\n")
        }
    }

    // spectra-scenario: cswap-login-recovery / Cancel from the panel
    @Test func abandonBrowserFromPanelAndRetryWithSameAccountManually() async throws {
        let fake = try FakeCswap(script: #"""
            set -eu
            printf '%s\n' "$*" >> "$0.events"
            case "$*" in
              "list --json")
                state=relogin_required
                if [ -e "$0.done" ]; then state=ok; fi
                printf '{"schemaVersion":1,"activeAccountNumber":1,"accounts":[{"number":1,"email":"primary@example.org","organizationUuid":"p","active":true,"usageStatus":"ok"},{"number":4,"email":"demo@example.org","organizationUuid":"demo","active":false,"usageStatus":"%s"}]}\n' "$state" ;;
              "login 4 --browser")
                trap 'touch "$0.stopping"; /bin/sleep 0.25; exit 0' INT
                touch "$0.waiting"
                read -r input ;;
              "login 4") touch "$0.done" ;;
              *) exit 9 ;;
            esac
            """#)
        let model = SwitcherModel { CswapClient(executable: fake.executable) }
        let ui = ToolWorkspace(switcher: model)
        var returned = false
        try await withPanel(model, workspace: ui, manage: { account in returned = account == nil }) { panel in
            let controller = ToolWindowController(workspace: ui)
            let window = controller.window
            window.alphaValue = 0
            window.ignoresMouseEvents = true
            window.orderBack(nil)
            defer { ui.interrupt(); window.orderOut(nil) }
            let tools = try #require(window.contentView)
            let expired = try #require(model.rows.last?.id)
            controller.prepare(expired)
            ui.set("browser", to: "1")
            controller.run()
            let waiting = fake.executable.appendingPathExtension("waiting")
            try await wait { FileManager.default.fileExists(atPath: waiting.path) }
            #expect(!model.canAct)
            let original = try #require(ui.terminal)
            try await press("switcher.returnToLogin", in: panel)
            try await wait { returned }
            controller.prepare(nil)
            #expect(ui.terminal === original)
            #expect(!controller.windowShouldClose(window))
            try await wait { window.attachedSheet?.defaultButtonCell != nil }
            try await press("switcher.cancelLogin", in: panel)
            try await wait { ui.interruptRequested }
            #expect(ui.busy && !model.canAct)
            controller.run()
            try await wait { !ui.busy }
            #expect(FileManager.default.fileExists(atPath: fake.executable.appendingPathExtension("stopping").path))
            #expect(ui.result == .cancelled)
            #expect(ui.terminal == nil && !original.isRunning)
            #expect(model.canAct && model.active?.id.number == 1)
            try await wait { window.attachedSheet == nil }
            try await wait { control("switcher.cancelLogin", in: panel) == nil }
            try await press("tools.retryLogin", in: tools)
            try await wait { ui.result == nil }
            #expect(!ui.busy && ui.terminal == nil)
            #expect(try ui.request().arguments == ["login", "4"])
            try await press("tools.run", in: tools)
            try await wait { ui.result != nil }
            #expect(ui.result == .loginVerified)
            #expect(model.active?.id.number == 1)
            #expect(try String(contentsOf: fake.executable.appendingPathExtension("events"), encoding: .utf8)
                    == "list --json\nlist --json\nlogin 4 --browser\nlist --json\nlist --json\nlogin 4\nlist --json\n")
        }
    }

    // spectra-scenario: cswap-login-recovery / Cancel from management
    @Test func manualLinkActionOnlyAppearsInManualLogin() async throws {
        let fake = try FakeCswap(script: #"""
            if [ "$1" = list ]; then
                printf '{"schemaVersion":1,"activeAccountNumber":null,"accounts":[]}\n'
            else
                printf 'Log in here:\nhttps://claude.ai/oauth/authorize?client_id=demo&state=test\n'
                read -r input
            fi
            """#)
        let model = SwitcherModel { CswapClient(executable: fake.executable) }
        try await withPanel(model) { _ in
            let controller = ToolWindowController(workspace: ToolWorkspace(switcher: model))
            let window = controller.window
            window.alphaValue = 0
            window.ignoresMouseEvents = true
            window.orderBack(nil)
            let ui = controller.workspace
            defer { ui.interrupt(); window.orderOut(nil) }
            let view = try #require(window.contentView)
            for browser in ["0", "1"] {
                ui.select(.login)
                ui.set("browser", to: browser)
                try await press("tools.run", in: view)
                try await wait { ui.terminal?.isRunning == true }
                try await wait { control("tools.run", in: view) == nil }
                if browser == "0" {
                    try await wait { control("tools.copyLoginLink", in: view) != nil }
                } else {
                    #expect(control("tools.copyLoginLink", in: view) == nil)
                }
                try await press("tools.cancelLogin", in: view)
                try await wait { !ui.busy }
                #expect(ui.terminal == nil)
                #expect(ui.result == .cancelled)
            }
        }
    }

    @Test func loginIgnoringFirstInterruptCanBeCancelledAgain() async throws {
        let fake = try FakeCswap(script: #"""
            if [ "$1" = list ]; then
                printf '{"schemaVersion":1,"activeAccountNumber":null,"accounts":[]}\n'
                exit 0
            fi
            [ "$1" = login ] || exit 10
            /bin/stty -isig
            trap 'if [ -e "$0.first" ]; then exit 130; fi; touch "$0.first"' INT
            touch "$0.waiting"
            while [ ! -e "$0.stop" ]; do
                /bin/sleep 0.05
            done
            """#)
        let model = SwitcherModel { CswapClient(executable: fake.executable) }
        let ui = ToolWorkspace(switcher: model)
        try await withPanel(model, workspace: ui) { panel in
            let controller = ToolWindowController(workspace: ui)
            let window = controller.window
            window.alphaValue = 0
            window.ignoresMouseEvents = true
            window.orderBack(nil)
            defer {
                try? Data().write(to: fake.executable.appendingPathExtension("stop"))
                ui.terminal?.interrupt()
                window.orderOut(nil)
            }
            let tools = try #require(window.contentView)
            controller.prepare(nil)
            controller.run()
            try await wait { FileManager.default.fileExists(atPath: fake.executable.path + ".waiting") }
            try await press("tools.cancelLogin", in: tools)
            try await wait { FileManager.default.fileExists(atPath: fake.executable.path + ".first") }
            #expect(ui.busy && ui.interruptRequested && model.status.isBusy)
            // The button is gone for two seconds, which a busy Mac can miss.
            try await wait { ui.loginPhase == .retryCancellation }
            try await press("switcher.cancelLogin", in: panel)
            try await wait { ui.result == .cancelled }
            #expect(!ui.busy && !model.status.isBusy && ui.terminal == nil)
        }
    }

    @Test func managementFormSelectionAndFileModes() async throws {
        let fake = ScriptedCswap([.list()])
        let model = SwitcherModel { fake }
        try await withPanel(model) { _ in
            let controller = ToolWindowController(workspace: ToolWorkspace(switcher: model))
            let window = controller.window
            window.alphaValue = 0
            window.ignoresMouseEvents = true
            window.orderBack(nil)
            defer { window.orderOut(nil) }
            let view = try #require(window.contentView)
            let form = controller.workspace
            controller.prepare(nil)
            try await wait { control("tools.run", in: view) != nil }
            #expect(control("tools.search", in: view) != nil)
            try await press("tools.item.move", in: view)
            try await wait { control("field.slot", in: view) != nil }
            #expect(control("field.account", in: view) != nil)
            form.select(.config)
            form.set("mode", to: "set")
            try await wait { control("field.key", in: view) != nil }
            #expect(control("field.value", in: view) != nil)
            form.select(.importAccounts)
            try await wait { control("field.path", in: view) != nil }
            let file = try #require(ToolWindowController.filePanel(for: .openFile) as? NSOpenPanel)
            #expect(file.canChooseFiles && !file.canChooseDirectories && !file.allowsMultipleSelection)
            let folder = try #require(ToolWindowController.filePanel(for: .directory) as? NSOpenPanel)
            #expect(folder.canChooseDirectories && !folder.canChooseFiles)
            let save = try #require(ToolWindowController.filePanel(for: .saveFile))
            #expect(!(save is NSOpenPanel))
            #expect(ToolWindowController.filePanel(for: .toggle) == nil)
            // Nothing runs while one of them is open, so Logos can quit.
            #expect([file, folder, save].allSatisfy { !$0.preventsApplicationTerminationWhenModal })
            // The panel can show another form while the user picks a file.
            let field = try #require(CswapTool.importAccounts.fields([:]).first { $0.id == "path" })
            form.select(.importAccounts)
            let asked = form.form
            for tool in [CswapTool.export, .importAccounts] {
                form.select(tool)
                controller.fill(field, of: asked, with: URL(filePath: "/fixture/import.cswap"))
                #expect(form.values["path"] == nil)
            }
            controller.fill(field, of: form.form, with: URL(filePath: "/fixture/import.cswap"))
            #expect(form.values["path"] == "/fixture/import.cswap")
            #expect(await fake.commands == [.list])
            form.select(.purge)
            controller.run()
            try await wait { window.attachedSheet?.defaultButtonCell != nil }
            let sheet = try #require(window.attachedSheet)
            let cancel = try #require(sheet.defaultButtonCell)
            cancel.performClick(nil)
            try await wait { !form.busy }
            #expect(form.terminal == nil)
            #expect(form.result == nil)
            #expect(await fake.commands == [.list])
            #expect(controller.windowShouldClose(window))
            window.close()
            #expect(form.values.isEmpty)
        }
    }
}
