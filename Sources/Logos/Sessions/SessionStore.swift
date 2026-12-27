import Foundation
import LogoSwitch
import Observation
import os

/// The sessions of every account: their records, which are saved, and what runs in their panes.
///
/// A window belongs to one account and shows the sessions of that account, so nothing ends when
/// a window closes or changes its account (#152).
@Observable
@MainActor
final class SessionStore {

    private var accounts: [String: AccountSessions]
    /// The account of every pane whose `claude` runs.
    private var running: [UUID: String] = [:]
    /// Keeps macOS from slowing Logos down while a session runs.
    @ObservationIgnored private(set) var activity: (any NSObjectProtocol)?
    /// What the user has to know, oldest first.
    private(set) var notices: [String] = []

    @ObservationIgnored let projects: ProjectList
    @ObservationIgnored private let services: PaneServices
    @ObservationIgnored private let file: SessionStateFile
    @ObservationIgnored private let lastWorkspace: WorkspacePersistence
    @ObservationIgnored private let isFirstLaunch: Bool
    @ObservationIgnored private var hasStartedUp = false
    @ObservationIgnored private var isSavingFailing = false
    /// Panes that were shown.
    @ObservationIgnored private var live: [UUID: PaneSession] = [:]
    /// What still ends after its pane was closed.
    @ObservationIgnored private var ending: [UUID: Task<Void, Never>] = [:]
    @ObservationIgnored private var closing: [ObjectIdentifier: PaneSession] = [:]
    /// Nothing may start in these while they are being removed.
    @ObservationIgnored private var leavingAccounts: Set<String> = []
    @ObservationIgnored private var leavingPanes: Set<UUID> = []
    @ObservationIgnored private var workspaces: [WorkspaceKey: ProjectWorkspace] = [:]
    @ObservationIgnored private(set) var isQuitting = false
    /// The account of the window used last, whose project the Settings window is about.
    var frontAccount: String? {
        didSet { if frontAccount != oldValue { save() } }
    }
    @ObservationIgnored private var windows: Set<UUID> = []
    /// The account for a window that is not opened for a certain one. While another window is open,
    /// that is up to the settings.
    var accountOfNextWindow: String? { windows.isEmpty ? frontAccount : nil }

    private struct WorkspaceKey: Hashable {
        let account: String
        let project: String?
    }

    init(
        persistence: SettingsPersistence, projects: ProjectList,
        lastWorkspace: WorkspacePersistence, services: PaneServices
    ) {
        self.projects = projects
        self.services = services
        self.lastWorkspace = lastWorkspace
        file = SessionStateFile(persistence: persistence)
        let saved = file.load()
        accounts = saved.accounts
        frontAccount = saved.frontAccount
        isFirstLaunch = saved.isFirstLaunch
        if let name = saved.keptFile {
            notices.append(
                "The saved tabs could not be read, so Logos starts without them. They are kept as \(name) in the settings folder.")
        }
    }

    func windowOpened(_ window: UUID) { windows.insert(window) }
    func windowClosed(_ window: UUID) { windows.remove(window) }

    // MARK: Records

    func sessions(of account: String) -> AccountSessions { accounts[account] ?? AccountSessions() }

    /// Changes the arrangement of an account, ends what runs in panes that are gone, and saves.
    func change(_ account: String, _ edit: (inout AccountSessions) -> Void) {
        var (after, gone) = result(of: edit, in: account)
        if !gone.isEmpty {
            // A tab can be reopened, and then needs the conversation it was in last.
            for pane in gone { live[pane]?.readReport() }
            (after, gone) = result(of: edit, in: account)
        }
        guard after != sessions(of: account) else { return }
        accounts[account] = after
        for pane in gone { close(pane) }
        save()
    }

    private func result(
        of edit: (inout AccountSessions) -> Void, in account: String
    ) -> (AccountSessions, gone: [UUID]) {
        let before = sessions(of: account)
        var after = before
        edit(&after)
        let kept = Set(after.panes.map(\.id))
        return (after, before.panes.map(\.id).filter { !kept.contains($0) })
    }

    private func save() {
        do {
            try file.save(accounts, frontAccount: frontAccount)
            isSavingFailing = false
        } catch {
            Log.session.error("sessions could not be saved: \(String(describing: error))")
            // Every change would fail the same way.
            if !isSavingFailing {
                notices.append(
                    "Changes to your tabs could not be saved. They may be missing the next time Logos starts.")
            }
            isSavingFailing = true
        }
    }

    /// Shows the tab and lets the user type in it.
    func select(_ tab: TabRecord, of account: String) {
        change(account) { $0.select(tab: tab.id) }
        session(for: tab.activePaneID, of: account).requestFocus()
    }

    func dismissNotice() {
        if !notices.isEmpty { notices.removeFirst() }
    }

    // MARK: Projects

    /// The listed projects, and those that only have sessions, for example because the list was
    /// lost.
    func shownProjects(of account: String) -> [Project] {
        projects.adding(sessions(of: account).projects.map { Project(path: $0.path, name: "") })
    }

    /// Shows this folder or workspace file as a project of the account.
    func openProject(at locator: String, in account: String) {
        let project = Project(path: locator, name: "")
        do {
            if projects.adding([project]) != projects.projects { try projects.add([project]) }
        } catch {
            Log.session.error("project list could not be saved: \(String(describing: error))")
            notices.append("The project could not be added to the list, because the list could not be saved.")
        }
        // The list can know the folder by another name.
        let known = projects.projects.first { RealPath.of($0.path) == RealPath.of(project.path) }
        let path = known?.path ?? project.path
        change(account) {
            $0.open(path)
            if $0.activeProject?.tabs.isEmpty == true {
                $0.addTab(in: path, folder: Self.workingFolder(of: path))
            }
        }
    }

    /// Ends the sessions of a project in every account and then takes it off the list.
    func removeProject(at path: String) async {
        let panes = Set(panes(ofProject: path))
        leavingPanes.formUnion(panes)
        defer { leavingPanes.subtract(panes) }
        await end(live.values.filter { panes.contains($0.id) })
        guard !isRunning(anyOf: Array(panes)) else {
            notices.append("The project was not removed, because a session in it could not be ended.")
            return
        }
        do {
            try projects.remove(path: path)
        } catch {
            Log.session.error("project list could not be saved: \(String(describing: error))")
            notices.append("The project was not removed, because the list could not be saved.")
            return
        }
        for account in accounts.keys {
            change(account) { $0.remove(project: path) }
            workspaces.removeValue(forKey: WorkspaceKey(account: account, project: path))?
                .preview.unbind()
        }
    }

    func addTab(in account: String) {
        guard let project = sessions(of: account).activeProject else { return }
        change(account) {
            $0.addTab(in: project.path, folder: Self.workingFolder(of: project.path))
        }
    }

    /// The first folder of a workspace file (#96), otherwise the folder itself.
    private static func workingFolder(of locator: String) -> String {
        guard CodeWorkspaceReader.isCodeWorkspaceFile(locator) else { return locator }
        return (try? CodeWorkspaceReader.read(codeWorkspaceFile: locator))?.firstFolder.path ?? locator
    }

    /// - Parameter project: `nil` for a window without a project.
    func workspace(of project: String?, in account: String) -> ProjectWorkspace {
        let key = WorkspaceKey(account: account, project: project)
        if let known = workspaces[key] { return known }
        let workspace = ProjectWorkspace(path: project, persistence: lastWorkspace)
        workspaces[key] = workspace
        return workspace
    }

    var frontWorkspace: ProjectWorkspace {
        let account = frontAccount ?? ""
        return workspace(of: sessions(of: account).activeProject?.path, in: account)
    }

    /// Opens what Logos was started with, or what an earlier version had open last. Only the
    /// first window does this.
    func startUp(in account: String, arguments: [String], currentDirectory: String) async {
        guard !hasStartedUp else { return }
        hasStartedUp = true
        let last = isFirstLaunch ? lastWorkspace.loadLastPath() : nil
        guard let locator = MainScene.resolveLaunchWorkspace(
            arguments: arguments, persisted: last,
            cwd: isFirstLaunch ? currentDirectory : "/",
            isSystem: { WorkspaceLoader.isSystemPath(WorkspaceLoader.canonical($0)) })
        else { return }
        let before = sessions(of: account)
        let exists = await MainScene.locatorExistsOffMain(locator)
        // The user can have opened something else meanwhile.
        if exists, sessions(of: account) == before { openProject(at: locator, in: account) }
    }

    // MARK: Running

    func session(for pane: UUID, of account: String) -> PaneSession {
        if let known = live[pane] { return known }
        let session = PaneSession(
            id: pane, accountID: account, folder: sessions(of: account).pane(pane)?.folder,
            services: services, keeper: self,
            predecessor: ending[pane])
        live[pane] = session
        return session
    }

    /// The panes of a project in every account.
    func panes(ofProject path: String) -> [UUID] {
        accounts.values.flatMap(\.projects).filter { $0.path == path }
            .flatMap(\.tabs).flatMap(\.layout.paneIDs)
    }

    func isRunning(anyOf panes: [UUID]) -> Bool { panes.contains { running[$0] != nil } }

    /// How many sessions of the account run, in any window or in none.
    func runningCount(of account: String?) -> Int { running.values.count { $0 == account } }

    private func close(_ pane: UUID) {
        guard let session = live.removeValue(forKey: pane) else { return }
        closing[ObjectIdentifier(session)] = session
        let end = session.close()
        ending[pane] = Task { [earlier = ending[pane]] in
            await earlier?.value
            await end.value
            // One that could not be ended is let go when its process is gone.
            if !session.isRunning { closing[ObjectIdentifier(session)] = nil }
        }
    }

    /// Waits until everything that was closed is gone.
    func settled() async {
        for task in ending.values { await task.value }
    }

    /// Ends every `claude` for quitting. The arrangement stays saved.
    func endAll() async {
        isQuitting = true
        await end(Array(live.values))
        await settled()
        services.reports.removeAll()
    }

    /// Ends the sessions of an account, and lets none start until `forget` or `keep`. The tabs
    /// stay, because removing the account can still fail.
    /// - Returns: Whether nothing of the account runs any more.
    func endSessions(of account: String) async -> Bool {
        leavingAccounts.insert(account)
        await end(live.values.filter { $0.accountID == account })
        await settled()
        return runningCount(of: account) == 0
    }

    /// The account was not removed after all.
    func keep(_ account: String) { leavingAccounts.remove(account) }

    private func end(_ sessions: [PaneSession]) async {
        await withTaskGroup(of: Void.self) { group in
            for session in sessions { group.addTask { await session.end() } }
        }
    }

    /// Drops what belongs to an account that is gone.
    func forget(_ account: String) {
        for (pane, session) in live where session.accountID == account { close(pane) }
        for (key, workspace) in workspaces where key.account == account {
            workspace.preview.unbind()
            workspaces[key] = nil
        }
        leavingAccounts.remove(account)
        if accounts.removeValue(forKey: account) != nil { save() }
    }
}

extension SessionStore: PaneKeeper {
    func mayStart(_ session: PaneSession) -> Bool {
        !isQuitting && !leavingAccounts.contains(session.accountID)
            && !leavingPanes.contains(session.id)
    }

    func record(of session: PaneSession) -> PaneRecord? {
        sessions(of: session.accountID).pane(session.id)
    }

    func update(_ session: PaneSession, _ change: (inout PaneRecord) -> Void) {
        let account = session.accountID
        if sessions(of: account).tab(of: session.id) != nil {
            self.change(account) { $0.update(pane: session.id, change) }
        } else {
            // A closed tab is not saved.
            accounts[account]?.update(pane: session.id, change)
        }
    }

    /// One that was closed keeps its conversation until its `claude` is gone.
    func isOpen(_ conversation: String, besides session: PaneSession) -> Bool {
        (Array(live.values) + closing.values).contains {
            $0 !== session && $0.conversation == conversation
        }
    }

    func runningChanged(_ session: PaneSession) {
        if session.isRunning {
            running[session.id] = session.accountID
        } else {
            if session.state == .closed { closing[ObjectIdentifier(session)] = nil }
            // A reopened pane can run already while the last `claude` in it still ended.
            if live[session.id] === session || live[session.id]?.isRunning != true {
                running[session.id] = nil
            }
        }
        if running.isEmpty {
            activity.map(ProcessInfo.processInfo.endActivity)
            activity = nil
        } else if activity == nil {
            // Without a window in front, macOS slows an app until its terminals hardly read
            // what `claude` prints. The Mac may still sleep.
            activity = ProcessInfo.processInfo.beginActivity(
                options: .userInitiatedAllowingIdleSystemSleep, reason: "claude is running")
        }
    }

    func focused(_ session: PaneSession) {
        change(session.accountID) { $0.activate(pane: session.id) }
    }
}
