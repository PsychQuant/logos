import Foundation
import LogosOrcaImport
@testable import LogosUsage
import LogosAccounts
import SwiftUI
import Testing
@testable import Logos

@Suite("Projects, accounts and windows", .serialized)
@MainActor
final class SessionStoreTests {

    private let bench = SessionBench()
    private var store: SessionStore { bench.store }
    deinit { try? FileManager.default.removeItem(atPath: bench.directory) }

    private func projects(_ account: String) -> [String] {
        store.sessions(of: account).projects.map(\.path)
    }

    private func shown(_ account: String) -> String? {
        store.sessions(of: account).activeProject?.path
    }

    @Test("the sessions of two accounts are apart")
    func switchingAccounts() async throws {
        let a = try bench.account("a"), b = try bench.account("b")
        for (account, folder, name) in [(a, "alpha", "Fix login"), (b, "beta", "Section 2")] {
            store.openProject(at: try bench.folder(folder), in: account)
            store.change(account) { $0.rename(tab: $0.activeTab!.id, to: name) }
            await bench.show(account)
        }
        let names = [a, b, a].map { store.sessions(of: $0).activeProject?.tabs.map(\.name) }
        #expect(names == [["Fix login"], ["Section 2"], ["Fix login"]])
        await bench.show(b)
        await bench.show(a)
        #expect(bench.terminals.count == 2)
        #expect(bench.terminals.allSatisfy { $0.requests.isEmpty })
    }

    // spectra-scenario: project-list / Opening a folder that is not in the list / a new folder
    @Test("a new folder")
    func openingAnUnlistedFolder() throws {
        let account = try bench.account("a")
        let alpha = try bench.folder("alpha"), beta = try bench.folder("beta")
        try bench.projects.add([Project(path: alpha, name: "Alpha")])
        store.openPicked(beta, in: account)
        store.openPicked(beta + "/", in: account)
        #expect(bench.projects.projects.map(\.name) == ["Alpha", "beta"])
        let shown = try #require(store.sessions(of: account).activeProject)
        #expect(shown.path == beta && shown.tabs.map(\.activePane.folder) == [beta])
        #expect(store.sessions(of: account).projects.count == 1)
    }

    @Test("a folder keeps its tabs when the list has another path to it")
    func anotherPathToTheFolder() throws {
        let a = try bench.account("a"), real = try bench.folder("real")
        let link = (real as NSString).deletingLastPathComponent + "/link"
        try FileManager.default.createSymbolicLink(atPath: link, withDestinationPath: real)
        store.openProject(at: link, in: a)
        let pane = try #require(bench.activePane(a)?.id)
        try bench.projects.remove(path: link)
        try bench.projects.add([Project(path: real, name: "")])
        bench.restart()
        #expect(bench.store.sessions(of: a).projects.map(\.path) == [real])
        #expect(bench.store.shownProjects(of: a).map(\.path) == [real])
        bench.store.openProject(at: link, in: a)
        #expect(bench.store.sessions(of: a).panes.map(\.id) == [pane])
    }

    // spectra-scenario: project-list / Removing a project with sessions / one project in two accounts
    @Test("one project in two accounts")
    func removingAProject() async throws {
        let a = try bench.account("a"), b = try bench.account("b"), alpha = try bench.folder("alpha")
        for account in [a, b] {
            store.openProject(at: alpha, in: account)
            await bench.show(account)
        }
        await store.removeProject(at: alpha)
        await store.settled()
        #expect(bench.terminals.map(\.requests) == [["stop"], ["stop"]])
        #expect(bench.projects.projects.isEmpty)
        #expect(projects(a).isEmpty && projects(b).isEmpty)
        #expect(FileManager.default.fileExists(atPath: alpha))
    }

    // spectra-scenario: session-restore / First launch after the update / one saved workspace
    @Test("one saved workspace")
    func firstLaunch() async throws {
        let account = try bench.account("a"), alpha = try bench.folder("alpha")
        bench.workspaceDefaults.saveLastPath(alpha)
        await store.startUp(in: account, arguments: ["Logos"], currentDirectory: "/")
        let sessions = store.sessions(of: account)
        #expect(sessions.projects.map(\.path) == [alpha])
        #expect(sessions.projects[0].tabs.map(\.panes.count) == [1])
        #expect(sessions.activePane?.folder == alpha)
    }

    // spectra-scenario: workspace / Sessions are saved / a project and another locator
    @Test("a project and another locator")
    func savedSessionsWin() async throws {
        let account = try bench.account("a")
        let alpha = try bench.folder("alpha"), beta = try bench.folder("beta")
        store.openProject(at: beta, in: account)
        bench.restart()
        bench.workspaceDefaults.saveLastPath(alpha)
        await store.startUp(in: account, arguments: ["Logos"], currentDirectory: alpha)
        #expect(shown(account) == beta)
        #expect(projects(account) == [beta])

        // A folder that is asked for is opened all the same.
        bench.restart()
        await store.startUp(
            in: account, arguments: ["Logos", "--workspace", alpha], currentDirectory: "/")
        #expect(shown(account) == alpha)
        // Only the first window starts anything.
        store.openProject(at: beta, in: account)
        await store.startUp(
            in: account, arguments: ["Logos", "--workspace", alpha], currentDirectory: "/")
        #expect(shown(account) == beta)
    }

    // spectra-scenario: workspace / Moving between projects / one open file each
    @Test("one open file each")
    func filesOfEachProject() throws {
        let account = try bench.account("a")
        let alpha = try bench.folder("alpha"), beta = try bench.folder("beta")
        for (path, file) in [(beta, "b.swift"), (alpha, "a.swift")] {
            store.openProject(at: path, in: account)
            store.workspace(of: path, in: account).files.openFile(at: "\(path)/\(file)")
        }
        var open: [String?] = []
        for path in [alpha, beta, alpha] {
            store.openProject(at: path, in: account)
            let files = store.workspace(of: shown(account)!, in: account).files
            #expect(files.openTabs.count == 1)
            open.append(files.activeTab.map { ($0.path as NSString).lastPathComponent })
        }
        #expect(open == ["a.swift", "b.swift", "a.swift"])
    }

    // spectra-scenario: workspace / First folder is the session cwd / cwd for the resolved multi-root workspace
    @Test("cwd for the resolved multi-root workspace")
    func workspaceFile() async throws {
        let account = try bench.account("a")
        let app = try bench.folder("myproj/app"), shared = try bench.folder("shared-lib")
        let file = "\(bench.directory)/work/myproj/all.code-workspace"
        try Data(#"{"folders": [{"path": "app"}, {"path": "../shared-lib"}]}"#.utf8)
            .write(to: URL(fileURLWithPath: file))
        store.openProject(at: file, in: account)
        store.change(account) { $0.split(.right) }
        await bench.show(account)
        #expect(bench.terminals.map { $0.started?.workingDirectory } == [app, app])
        #expect(app != shared)

        store.addTab(in: account)
        #expect(bench.activePane(account)?.folder == app)
    }

    // spectra-scenario: session-restore / The arrangement cannot be saved / a folder that cannot be written
    @Test("a folder that cannot be written")
    func savingFails() throws {
        let account = try bench.account("a"), alpha = try bench.folder("alpha")
        store.openProject(at: alpha, in: account)
        let settings = bench.directory + "/settings"
        func setPermissions(_ mode: Int) throws {
            try FileManager.default.setAttributes([.posixPermissions: mode], ofItemAtPath: settings)
        }
        try setPermissions(0o500)
        store.addTab(in: account)
        store.addTab(in: account)
        #expect(store.sessions(of: account).activeProject?.tabs.count == 3)
        #expect(store.notices.count == 1)

        // Once it works again, the next failure is worth telling.
        try setPermissions(0o700)
        store.addTab(in: account)
        store.dismissNotice()
        #expect(store.notices.isEmpty)
        try setPermissions(0o500)
        store.addTab(in: account)
        #expect(store.notices.count == 1)
        try setPermissions(0o700)
    }

    @Test("a file that could not be used is named")
    func unusableFile() throws {
        let path = bench.directory + "/settings/sessions.json"
        try Data("half".utf8).write(to: URL(fileURLWithPath: path))
        bench.restart()
        let kept = try FileManager.default
            .contentsOfDirectory(atPath: bench.directory + "/settings")
            .first { $0.hasPrefix("sessions-") }
        let name = try #require(kept), notice = try #require(store.notices.first)
        #expect(notice.contains(name))
    }

    // spectra-scenario: agent-sessions / Accounts in use / counting
    @Test("counting")
    func countingRunningSessions() async throws {
        let a = try bench.account("a"), b = try bench.account("b"), alpha = try bench.folder("alpha")
        store.openProject(at: alpha, in: a)
        store.change(a) { $0.split(.right) }
        await bench.show(a)
        store.addTab(in: a)
        store.openProject(at: alpha, in: b)
        await bench.show(b)
        bench.terminals[2].onExit(0)
        // What the usage window shows. A row says nothing about 0.
        func shown(_ id: String) -> Int {
            let found = DiscoveredAccount(
                configDir: URL(fileURLWithPath: "/tmp/\(id)"), isDefault: false, identity: nil)
            return AccountUsageWindow.row(
                for: AccountUsageModel(account: found, registryAccountId: id), in: store).runningSessions
        }
        #expect([a, b].map(shown) == [2, 0])
        #expect([2, 1, 0].map { AccountHeader.activeChipText($0)?._resolveText(in: .init()) }
            == ["使用中 ×2", "使用中 ×1", nil])
        // The rows as they are drawn, for one account so that only the number differs.
        func drawn(_ id: String) -> Data? {
            let row = AccountUsageWindow.row(for: AccountUsageModel(
                account: DiscoveredAccount(
                    configDir: URL(fileURLWithPath: "/tmp/x"), isDefault: false, identity: nil),
                registryAccountId: id), in: store)
            return ImageRenderer(content: row.frame(width: 400)).nsImage?.tiffRepresentation
        }
        let two = try #require(drawn(a)), none = try #require(drawn(b))
        #expect(two != none && none == drawn("not running"))

        let pane = try #require(store.sessions(of: a).activeProject?.tabs[0].panes[0].id)
        store.change(a) { $0.close(pane: pane) }
        await store.settled()
        #expect(shown(a) == 1)
        #expect(drawn(a) != two && drawn(a) != none)
    }

    @Test("the usage of a pane is read for the folder in which its claude works")
    func usageFolder() async throws {
        let a = try bench.account("a"), alpha = try bench.folder("alpha")
        store.openProject(at: alpha, in: a)
        await bench.show(a)
        #expect(bench.usageFolders == [alpha])
    }

    // spectra-scenario: session-restore / The account of the only window / the account used last
    @Test("the account used last")
    func accountOfOnlyWindow() async throws {
        let a = try bench.account("a"), b = try bench.account("b")
        await store.startUp(in: a, arguments: ["Logos"], currentDirectory: "/")
        store.openProject(at: try bench.folder("alpha"), in: a)
        #expect(store.accountOfNextWindow == nil)
        let first = UUID(), second = UUID()
        // What the windows do when they are used.
        func use(_ account: String, isKey: Bool = true) {
            WindowRoot.noteFrontAccount(account, isKey: isKey, store: store, accounts: bench.accounts)
        }
        store.windowOpened(first)
        use(a)
        store.windowOpened(second)
        use(b)
        use(a, isKey: false)
        // Another window shows the default account.
        #expect(store.accountOfNextWindow == nil)
        store.windowClosed(first)
        #expect(store.accountOfNextWindow == nil)
        store.windowClosed(second)
        #expect(store.accountOfNextWindow == b)
        bench.restart()
        bench.accounts.setActive(a)
        #expect(WindowRoot.firstAccount(presented: nil, store: store, accounts: bench.accounts) == b)
        #expect(projects(a).count == 1)
    }

    // spectra-scenario: agent-sessions / Sessions in the background / one session
    @Test("one session")
    func background() async throws {
        let a = try bench.account("a")
        store.openProject(at: try bench.folder("alpha"), in: a)
        #expect(store.activity == nil)
        await bench.show(a)
        #expect(store.activity != nil)
        bench.terminals[0].onExit(0)
        #expect(store.activity == nil)
    }

    // spectra-scenario: orca-settings-import / Another program for claude / another program
    @Test("another program")
    func anotherProgram() async throws {
        let a = try bench.account("a")
        store.openProject(at: try bench.folder("alpha"), in: a)
        await bench.show(a)
        let persistence = SettingsPersistence(directory: bench.directory + "/settings")
        let orca = OrcaImportModel(
            general: GeneralSettings(persistence: persistence),
            terminal: TerminalConfig(persistence: persistence),
            advanced: bench.settings, projects: bench.projects,
            machine: .init(
                isFontInstalled: { _ in true }, locateProgram: { $0 },
                folderExists: { _ in true }, replaceFile: SettingsBatch.rename))
        var settings = OrcaSettings()
        settings.program = "/opt/claude-next"
        orca.show(settings)
        orca.apply()
        #expect(bench.terminals[0].requests.isEmpty)
        store.addTab(in: a)
        await bench.show(a)
        #expect(bench.terminals.map(\.started?.executablePath) == ["/bin/claude", "/opt/claude-next"])
        #expect(bench.terminals[0].requests.isEmpty)
    }

    // spectra-scenario: project-list / Changing the order / the last of three first
    @Test("the last of three first")
    func orderOfProjects() throws {
        for name in ["alpha", "beta", "gamma"] {
            try bench.projects.add([Project(path: try bench.folder(name), name: name)])
        }
        let paths = bench.projects.projects.map(\.path)
        store.moveProject(at: paths[2], to: 0)
        #expect(bench.projects.projects.map(\.name) == ["gamma", "alpha", "beta"])
        let saved = ProjectList(persistence: SettingsPersistence(directory: bench.directory + "/settings"))
        #expect(saved.projects.map(\.name) == ["gamma", "alpha", "beta"])
        store.moveProject(at: paths[2], by: 1)
        #expect(bench.projects.projects.map(\.name) == ["alpha", "gamma", "beta"])
        // At the end there is nowhere to go.
        store.moveProject(at: paths[1], by: 1)
        store.moveProject(at: paths[0], by: -1)
        #expect(bench.projects.projects.map(\.name) == ["alpha", "gamma", "beta"])
    }

    @Test("picking an open workspace again reads it again")
    func pickingAgain() async throws {
        let a = try bench.account("a"), alpha = try bench.folder("alpha")
        store.openPicked(alpha, in: a)
        let workspace = store.workspace(of: alpha, in: a)
        await workspace.load()
        func names() -> [String] { (workspace.files.rootNode?.children ?? []).map(\.displayName) }
        #expect(workspace.files.rootNode != nil && names().isEmpty)
        try Data().write(to: URL(fileURLWithPath: alpha + "/new.txt"))
        store.openPicked(alpha, in: a)
        for _ in 0..<100 where names().isEmpty { try await Task.sleep(for: .milliseconds(20)) }
        #expect(names() == ["new.txt"])
        #expect(store.sessions(of: a).activeProject?.tabs.count == 1)
    }

    @Test("a folder that is not in the list leaves the sidebar with its last tab")
    func unsavedProject() throws {
        let a = try bench.account("a"), alpha = try bench.folder("alpha")
        let settings = bench.directory + "/settings"
        try FileManager.default.createDirectory(atPath: settings, withIntermediateDirectories: true)
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: settings)
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: settings)
        }
        store.openProject(at: alpha, in: a)
        #expect(store.projects.projects.isEmpty)
        #expect(store.shownProjects(of: a).map(\.path) == [alpha])
        store.change(a) { $0.close(tab: $0.activeTab!.id) }
        #expect(store.shownProjects(of: a).isEmpty)
    }

    // spectra-scenario: project-list / Picking what could not be read / a workspace file that was repaired
    @Test("a workspace file that was repaired")
    func pickingARepairedFile() async throws {
        let a = try bench.account("a"), alpha = try bench.folder("alpha")
        let file = (alpha as NSString).deletingLastPathComponent + "/both.code-workspace"
        try "{".write(toFile: file, atomically: true, encoding: .utf8)
        store.openPicked(file, in: a)
        let workspace = store.workspace(of: file, in: a)
        await workspace.load()
        #expect(workspace.files.rootNode == nil)
        #expect(bench.activePane(a)?.folder == (alpha as NSString).deletingLastPathComponent)

        try #"{"folders":[{"path":"alpha"}]}"#.write(toFile: file, atomically: true, encoding: .utf8)
        store.openPicked(file, in: a)
        for _ in 0..<100 where workspace.files.rootNode == nil {
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect(workspace.files.roots.map(\.path) == [alpha])
    }

    // spectra-scenario: workspace / Starting with a folder and a saved project / another folder than the saved one
    @Test("another folder than the saved one")
    func launchFolderBeforeTheSavedProject() async throws {
        let a = try bench.account("a"), alpha = try bench.folder("alpha"), beta = try bench.folder("beta")
        store.openProject(at: alpha, in: a)
        bench.restart()
        let old = bench.store.session(for: try #require(bench.activePane(a)?.id), of: a)
        bench.store.beginStartUp(in: a, arguments: ["Logos", "--workspace", beta], currentDirectory: "/")
        old.show(in: UUID())
        await old.settled()
        #expect(bench.terminals.isEmpty && old.state == .idle)
        #expect(bench.store.sessions(of: a).activeProject?.path == beta)
        await bench.show(a)
        #expect(bench.terminals.map(\.started?.workingDirectory) == [beta])
        bench.store.openProject(at: alpha, in: a)
        await bench.show(a)
        #expect(old.state == .running)
    }

    // spectra-scenario: project-list / The list cannot be saved / removing a project with a session
    @Test("removing a project with a session")
    func removingWhenTheListCannotBeSaved() async throws {
        let a = try bench.account("a"), alpha = try bench.folder("alpha")
        store.openProject(at: alpha, in: a)
        await bench.show(a)
        let settings = bench.directory + "/settings"
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: settings)
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: settings)
        }
        await store.removeProject(at: alpha)
        #expect(bench.terminals[0].requests.isEmpty)
        #expect(store.runningCount(of: a) == 1)
        #expect(store.projects.projects.map(\.path) == [alpha])
        #expect(store.notices.count == 1)
    }

    // spectra-scenario: workspace / Starting without a saved project / the folder of the launch
    @Test("the folder of the launch", arguments: [false, true])
    func launchFolder(hasProject: Bool) async throws {
        let a = try bench.account("a"), alpha = try bench.folder("alpha"), beta = try bench.folder("beta")
        await store.startUp(in: a, arguments: ["Logos"], currentDirectory: "/")
        if hasProject { store.openProject(at: beta, in: a) }
        bench.restart()
        await bench.store.startUp(in: a, arguments: ["Logos"], currentDirectory: alpha)
        #expect(bench.store.sessions(of: a).activeProject?.path == (hasProject ? beta : alpha))
    }

    @Test("a project stays in the list until its sessions have ended, and none starts meanwhile")
    func removingWaits() async throws {
        let a = try bench.account("a"), alpha = try bench.folder("alpha")
        bench.makeTerminal = { [bench] in
            let terminal = FakeTerminal()
            terminal.isStubborn = bench.terminals.isEmpty
            return terminal
        }
        store.openProject(at: alpha, in: a)
        let first = try #require(await bench.show(a).first)
        store.change(a) { $0.split(.right) }
        let second = try #require(store.sessions(of: a).activePane?.id)
        let removal = Task { await store.removeProject(at: alpha) }
        while bench.terminals[0].requests.isEmpty { await Task.yield() }
        #expect(bench.projects.projects.count == 1)
        let late = store.session(for: second, of: a)
        late.show(in: UUID())
        await late.settled()
        #expect(late.state == .ended)

        bench.terminals[0].onExit(0)
        await removal.value
        await first.settled()
        #expect(bench.projects.projects.isEmpty)
        #expect(bench.terminals.count == 1)
    }

    @Test("removing a project also waits for tabs that were just closed, and starts no new ones")
    func removingWithClosedAndNewTabs() async throws {
        let a = try bench.account("a"), alpha = try bench.folder("alpha")
        bench.makeTerminal = {
            let terminal = FakeTerminal()
            terminal.isStubborn = true
            return terminal
        }
        store.openProject(at: alpha, in: a)
        let first = try #require(await bench.show(a).first?.id)
        store.change(a) { $0.close(pane: first) }
        let removal = Task { await store.removeProject(at: alpha) }
        await Task.yield()
        store.addTab(in: a)
        let new = try #require(await bench.show(a).first)
        #expect(new.state == .ended)
        #expect(bench.projects.projects.count == 1)

        bench.terminals[0].onExit(0)
        await removal.value
        #expect(bench.projects.projects.isEmpty)
        #expect(bench.terminals.count == 1)
    }

    @Test("quitting before the first launch has finished does not end it")
    func interruptedFirstLaunch() async throws {
        let a = try bench.account("a"), alpha = try bench.folder("alpha")
        bench.workspaceDefaults.saveLastPath(alpha)
        store.frontAccount = a
        bench.restart()
        await bench.store.startUp(in: a, arguments: ["Logos"], currentDirectory: "/")
        #expect(bench.store.sessions(of: a).projects.map(\.path) == [alpha])
        // Now it has, and the workspace is not opened again.
        bench.store.change(a) { $0.remove(project: alpha) }
        bench.restart()
        await bench.store.startUp(in: a, arguments: ["Logos"], currentDirectory: "/")
        #expect(bench.store.sessions(of: a).projects.isEmpty)
    }

    @Test("an account can be removed once at a time, and opens nothing meanwhile")
    func removingTwice() async throws {
        let a = try bench.account("a")
        #expect(store.startRemoving(a))
        #expect(!store.startRemoving(a))
        bench.workspaceDefaults.saveLastPath(try bench.folder("alpha"))
        await store.startUp(in: a, arguments: ["Logos"], currentDirectory: "/")
        #expect(store.sessions(of: a).projects.isEmpty)
    }

    @Test("no session starts in an account that is being removed, unless it stays")
    func removingAnAccount() async throws {
        let a = try bench.account("a")
        store.openProject(at: try bench.folder("alpha"), in: a)
        await bench.show(a)
        #expect(await store.endSessions(of: a))
        store.addTab(in: a)
        let late = try #require(await bench.show(a).first)
        #expect(late.state == .ended)
        #expect(bench.terminals.count == 1)
        store.keep(a)
        late.restart(.continuing)
        await late.settled()
        #expect(late.state == .running)
    }

    @Test("an account is not removed while a claude of it cannot be ended")
    func unendingSession() async throws {
        bench.grace = .milliseconds(50)
        bench.forcedGrace = .milliseconds(50)
        bench.makeTerminal = {
            let terminal = FakeTerminal()
            terminal.isStubborn = true
            return terminal
        }
        let a = try bench.account("a")
        store.openProject(at: try bench.folder("alpha"), in: a)
        await bench.show(a)
        #expect(await !store.endSessions(of: a))
        #expect(bench.terminals[0].requests == ["stop", "force"])
        store.keep(a)

        let project = try #require(bench.projects.projects.first?.path)
        await store.removeProject(at: project)
        #expect(bench.projects.projects.count == 1)
        #expect(store.notices.count == 1)

        // Closed, it still counts and keeps its conversation until it is gone.
        store.change(a) { $0.close(tab: $0.activeTab!.id) }
        await store.settled()
        #expect(store.runningCount(of: a) == 1)
        bench.terminals[0].onExit(nil)
        #expect(store.runningCount(of: a) == 0)
    }

    // spectra-scenario: cswap-switcher / Sessions of several accounts / two of three
    @Test("two of three")
    func sessionsWithTheSharedLogin() async throws {
        #expect(store.sessionsWithSharedLogin == 0)
        guard case .added = bench.accounts.addSystemDefaultAccount() else {
            Issue.record("no system account")
            return
        }
        let system = Account.systemDefaultID, own = try bench.account("a")
        let alpha = try bench.folder("alpha")
        for account in [system, own] {
            store.openProject(at: alpha, in: account)
            await bench.show(account)
        }
        store.addTab(in: system)
        await bench.show(system)
        #expect(store.sessionsWithSharedLogin == 2)
        store.change(system) { $0.close(tab: $0.activeTab!.id) }
        await store.settled()
        #expect(store.sessionsWithSharedLogin == 1)
        #expect(store.runningCount(of: own) == 1)
    }

    @Test("quitting ends every session and keeps the arrangement")
    func quitting() async throws {
        let a = try bench.account("a"), b = try bench.account("b"), alpha = try bench.folder("alpha")
        for account in [a, b] {
            store.openProject(at: alpha, in: account)
            await bench.show(account)
        }
        let before = store.sessions(of: a)
        await store.endAll()
        #expect(bench.terminals.map(\.requests) == [["stop"], ["stop"]])
        #expect(await bench.gateways.activeAccountIDs.isEmpty)
        bench.restart()
        #expect(store.sessions(of: a) == before)
    }

    @Test("nothing starts while Logos quits")
    func startingWhileQuitting() async throws {
        let account = try bench.account("a")
        store.openProject(at: try bench.folder("alpha"), in: account)
        await store.endAll()
        await bench.show(account)
        #expect(bench.terminals.allSatisfy { $0.started == nil })
    }
}
