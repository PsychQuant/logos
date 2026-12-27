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
    /// An earlier version saved no sessions, and what it had open was not opened yet.
    @ObservationIgnored private var isFirstLaunch: Bool
    @ObservationIgnored private var hasStartedUp = false
    @ObservationIgnored private var startingUp: Task<Void, Never>?
    @ObservationIgnored private var isSavingFailing = false
    /// Panes that were shown.
    @ObservationIgnored private var live: [UUID: PaneSession] = [:]
    /// What still ends after its pane was closed.
    @ObservationIgnored private var ending: [UUID: Task<Void, Never>] = [:]
    @ObservationIgnored private var closing: [ObjectIdentifier: Closing] = [:]
    /// Nothing may start in these while they are being removed.
    @ObservationIgnored private var leavingAccounts: Set<String> = []
    @ObservationIgnored private var leavingProjects: Set<String> = []
    @ObservationIgnored private var workspaces: [WorkspaceKey: ProjectWorkspace] = [:]
    @ObservationIgnored private(set) var isQuitting = false
    /// The account of the window used last, whose project the Settings window is about.
    var frontAccount: String? {
        // `sessions.json` ends the first launch, so it has to wait for the end of that.
        didSet { if frontAccount != oldValue, !isFirstLaunch { save() } }
    }
    @ObservationIgnored private var windows: Set<UUID> = []
    /// The account for a window that is not opened for a certain one. While another window is open,
    /// that is up to the settings.
    var accountOfNextWindow: String? { windows.isEmpty ? frontAccount : nil }

    /// A session whose pane is gone. It stays here until its `claude` is gone too.
    private struct Closing {
        let session: PaneSession
        let project: String?
        let end: Task<Void, Never>
    }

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
        // The two files can have been saved at different times.
        accounts = saved.accounts.mapValues { sessions in
            var sessions = sessions
            for project in projects.projects { sessions.respell(as: project.path) }
            return sessions
        }
        frontAccount = saved.frontAccount
        isFirstLaunch = saved.isFirstLaunch
        if let name = saved.keptFile {
            notices.append(
                "The saved tabs could not be read, so Logos starts without them. They are kept as \(name) in the settings folder.")
        } else if saved.isInTheWay {
            notices.append(
                "The saved tabs could not be read, so Logos starts without them. New tabs are not saved as long as sessions.json cannot be moved away in the settings folder.")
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
        let projects = gone.map { sessions(of: account).projectPath(of: $0) }
        accounts[account] = after
        for (pane, project) in zip(gone, projects) { close(pane, in: project) }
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
        projects.adding(sessions(of: account).projects.filter { !$0.tabs.isEmpty }
            .map { Project(path: $0.path, name: "") })
    }

    /// Moves a listed project up (-1) or down (1).
    func moveProject(at path: String, by offset: Int) {
        guard let index = projects.projects.firstIndex(where: { $0.path == path }) else { return }
        moveProject(at: path, to: index + offset)
    }

    func moveProject(at path: String, to index: Int) {
        do {
            try projects.move(path: path, to: index)
        } catch {
            Log.session.error("project list could not be saved: \(String(describing: error))")
            notices.append("The project was not moved, because the list could not be saved.")
        }
    }

    /// Opens what the user picked in the open panel or in the menu, and reads it again when it is open already.
    func openPicked(_ locator: String, in account: String) {
        let path = openProject(at: locator, in: account)
        // One that is new is read when it is shown.
        guard let files = workspaces[WorkspaceKey(account: account, project: path)]?.files
        else { return }
        Task { await files.openWorkspaceAsync(at: path) }
    }

    /// Shows this folder or workspace file as a project of the account.
    /// - Returns: The path of the project, which the list can know by another name.
    @discardableResult
    func openProject(at locator: String, in account: String) -> String {
        let project = Project(path: locator, name: "")
        do {
            if projects.adding([project]) != projects.projects { try projects.add([project]) }
        } catch {
            Log.session.error("project list could not be saved: \(String(describing: error))")
            notices.append("The project could not be added to the list, because the list could not be saved.")
        }
        let known = projects.projects.first { RealPath.of($0.path) == RealPath.of(project.path) }
        let path = known?.path ?? project.path
        change(account) {
            $0.respell(as: path)
            $0.open(path)
            if $0.activeProject?.tabs.isEmpty == true {
                $0.addTab(in: path, folder: Self.workingFolder(of: path))
            }
        }
        return path
    }

    /// Ends the sessions of a project in every account and then takes it off the list.
    func removeProject(at path: String) async {
        guard leavingProjects.insert(path).inserted else { return }
        defer { leavingProjects.remove(path) }
        // Before anything ends, because what a session was doing is lost then.
        guard didSave({ try projects.checkSaving() }) else { return }
        await end(live.values.filter { project(of: $0) == path })
        for closing in closing.values where closing.project == path { await closing.end.value }
        let remaining = live.values.filter { project(of: $0) == path }
            + closing.values.filter { $0.project == path }.map(\.session)
        guard !remaining.contains(where: \.isRunning) else {
            notices.append("The project was not removed, because a session in it could not be ended.")
            return
        }
        guard didSave({ try projects.remove(path: path) }) else { return }
        for account in accounts.keys {
            change(account) { $0.remove(project: path) }
            workspaces.removeValue(forKey: WorkspaceKey(account: account, project: path))?
                .preview.unbind()
        }
    }

    private func didSave(_ change: () throws -> Void) -> Bool {
        do {
            try change()
            return true
        } catch {
            Log.session.error("project list could not be saved: \(String(describing: error))")
            notices.append("The project was not removed, because the list could not be saved.")
            return false
        }
    }

    func addTab(in account: String) {
        guard let project = sessions(of: account).activeProject else { return }
        change(account) {
            $0.addTab(in: project.path, folder: Self.workingFolder(of: project.path))
        }
    }

    /// The first folder of a workspace file (#96), otherwise the folder itself. The folder of a
    /// file that cannot be read stands in for the ones it would name.
    private static func workingFolder(of locator: String) -> String {
        guard CodeWorkspaceReader.isCodeWorkspaceFile(locator) else { return locator }
        return (try? CodeWorkspaceReader.read(codeWorkspaceFile: locator))?.firstFolder.path
            ?? (locator as NSString).deletingLastPathComponent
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
        defer {
            if isFirstLaunch, !isQuitting {
                isFirstLaunch = false
                save()
            }
        }
        let last = isFirstLaunch ? lastWorkspace.loadLastPath() : nil
        guard let locator = MainScene.resolveLaunchWorkspace(
            arguments: arguments, persisted: last,
            // Without anything saved, the folder Logos was started in is as good as any.
            cwd: sessions(of: account).projects.isEmpty ? currentDirectory : "/",
            isSystem: { WorkspaceLoader.isSystemPath(WorkspaceLoader.canonical($0)) })
        else { return }
        let before = sessions(of: account)
        let exists = await MainScene.locatorExistsOffMain(locator)
        // Meanwhile the user can have opened something else, removed the account or quit.
        guard exists, sessions(of: account) == before, !isQuitting,
              !leavingAccounts.contains(account),
              services.accounts.accounts.contains(where: { $0.id == account })
        else { return }
        openProject(at: locator, in: account)
    }

    /// Starts up without keeping the caller, so that panes that are shown next wait for it.
    func beginStartUp(in account: String, arguments: [String], currentDirectory: String) {
        guard !hasStartedUp, startingUp == nil else { return }
        startingUp = Task {
            await startUp(in: account, arguments: arguments, currentDirectory: currentDirectory)
            startingUp = nil
        }
    }

    func isInFrontAfterStartUp(_ session: PaneSession) async -> Bool {
        guard let startingUp else { return true }
        await startingUp.value
        return sessions(of: session.accountID).activeTab?.panes.contains { $0.id == session.id } == true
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

    var hasRunning: Bool { !running.isEmpty }

    /// How many sessions of the account run, in any window or in none.
    func runningCount(of account: String?) -> Int { running.values.count { $0 == account } }

    /// The system account has no login of its own, but the one that `cswap` changes (#166).
    var sessionsWithSharedLogin: Int { runningCount(of: Account.systemDefaultID) }

    private func project(of session: PaneSession) -> String? {
        sessions(of: session.accountID).projectPath(of: session.id)
    }

    /// - Parameter project: The one the pane was in.
    private func close(_ pane: UUID, in project: String?) {
        guard let session = live.removeValue(forKey: pane) else { return }
        let closed = session.close()
        let end = Task { [earlier = ending[pane]] in
            await earlier?.value
            await closed.value
            // One that could not be ended is let go when its process is gone.
            if !session.isRunning { closing[ObjectIdentifier(session)] = nil }
        }
        closing[ObjectIdentifier(session)] = Closing(session: session, project: project, end: end)
        ending[pane] = end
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
        // One more try for those that could not be ended before.
        await end(closing.values.map(\.session).filter(\.isRunning))
        services.reports.removeAll()
    }

    /// Lets nothing start in the account until `forget` or `keep`.
    /// - Returns: `false` when the account is being removed already.
    func startRemoving(_ account: String) -> Bool { leavingAccounts.insert(account).inserted }

    /// Ends the sessions of an account, and lets none start until `forget` or `keep`. The tabs
    /// stay, because removing the account can still fail.
    /// - Returns: Whether nothing of the account runs any more.
    func endSessions(of account: String) async -> Bool {
        leavingAccounts.insert(account)
        await end(live.values.filter { $0.accountID == account })
        for closing in closing.values where closing.session.accountID == account {
            await closing.end.value
        }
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
        for (pane, session) in live where session.accountID == account {
            close(pane, in: project(of: session))
        }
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
            && !(project(of: session).map(leavingProjects.contains) ?? false)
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
        (Array(live.values) + closing.values.map(\.session)).contains {
            $0 !== session && $0.accountID == session.accountID
                && $0.conversation?.lowercased() == conversation.lowercased()
        }
    }

    func hasPredecessor(_ session: PaneSession) -> Bool {
        closing.values.contains { $0.session.id == session.id && $0.session.isRunning }
    }

    func conversationChanged() {
        for session in live.values { session.checkSharing() }
    }

    func runningChanged(_ session: PaneSession) {
        running[session.id] = session.isRunning ? session.accountID : nil
        if !session.isRunning { closing[ObjectIdentifier(session)] = nil }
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
