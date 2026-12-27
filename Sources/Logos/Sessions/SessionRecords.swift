import Foundation
import LogoSwitch

/// A place for one `claude`: where it works and which conversation it is in.
struct PaneRecord: Codable, Equatable, Identifiable, Sendable {
    let id: UUID
    let folder: String
    var conversation: String?
    /// `claude` has answered in this conversation, so there is something to continue.
    var isUsed = false
    /// A new conversation of which there was no sign yet. When there is one after all, the pane is
    /// in it, whatever happened to Logos meanwhile.
    var next: String?
    /// What `claude` calls the conversation. Tells the tabs apart that did not start yet.
    var title: String?

    init(id: UUID = UUID(), folder: String) {
        self.id = id
        self.folder = folder
    }

    /// What was read from a file can hold something else than ids.
    var namesConversations: Bool {
        [conversation, next].allSatisfy { $0.map { UUID(uuidString: $0) != nil } ?? true }
    }

    /// Goes to another conversation.
    mutating func enter(_ conversation: String?, isUsed: Bool, title: String?) {
        self.conversation = conversation
        self.isUsed = isUsed
        self.title = title
        next = nil
    }
}

struct TabRecord: Codable, Equatable, Identifiable, Sendable {
    let id: UUID
    /// The name the user gave it.
    var name: String?
    private(set) var layout: PaneLayout
    private(set) var panes: [PaneRecord]
    private(set) var activePaneID: UUID
    /// The pane that fills the tab, if one does.
    private(set) var filledPaneID: UUID?

    init(folder: String) {
        let pane = PaneRecord(folder: folder)
        id = UUID()
        layout = .pane(pane.id)
        panes = [pane]
        activePaneID = pane.id
    }

    var activePane: PaneRecord { panes.first { $0.id == activePaneID }! }
    var shownPaneIDs: [UUID] { filledPaneID.map { [$0] } ?? layout.paneIDs }

    var title: String {
        name ?? activePane.title ?? URL(fileURLWithPath: activePane.folder).lastPathComponent
    }

    mutating func split(_ side: PaneLayout.Side) {
        let pane = PaneRecord(folder: activePane.folder)
        layout = layout.splitting(activePaneID, side, adding: pane.id)
        panes.append(pane)
        activate(pane.id)
    }

    /// Closing the only pane is closing the tab, which this cannot do.
    mutating func close(_ pane: UUID) {
        guard let (rest, neighbor) = layout.removing(pane) else { return }
        layout = rest
        panes.removeAll { $0.id == pane }
        filledPaneID = nil
        if activePaneID == pane { activePaneID = neighbor }
    }

    mutating func activate(_ pane: UUID) {
        guard panes.contains(where: { $0.id == pane }) else { return }
        activePaneID = pane
        if filledPaneID != pane { filledPaneID = nil }
    }

    mutating func toggleFill() {
        filledPaneID = filledPaneID == nil && panes.count > 1 ? activePaneID : nil
    }

    mutating func moveBorder(_ border: UUID, to position: Double) {
        layout = layout.moving(border, to: position)
    }

    mutating func equalize() { layout = layout.equalized() }

    mutating func update(_ pane: UUID, _ change: (inout PaneRecord) -> Void) {
        guard let index = panes.firstIndex(where: { $0.id == pane }) else { return }
        change(&panes[index])
    }
}

extension TabRecord {
    /// A tab whose parts do not belong together must not be shown.
    init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(UUID.self, forKey: .id)
        name = try values.decodeIfPresent(String.self, forKey: .name)
        layout = try values.decode(PaneLayout.self, forKey: .layout)
        panes = try values.decode([PaneRecord].self, forKey: .panes)
        activePaneID = try values.decode(UUID.self, forKey: .activePaneID)
        filledPaneID = try values.decodeIfPresent(UUID.self, forKey: .filledPaneID)
        let ids = Set(panes.map(\.id))
        guard layout.isShowable, panes.allSatisfy(\.namesConversations), ids.count == panes.count, ids.count == layout.paneIDs.count,
              ids == Set(layout.paneIDs), ids.contains(activePaneID),
              filledPaneID == nil || filledPaneID == activePaneID
        else {
            throw DecodingError.dataCorruptedError(
                forKey: .panes, in: values, debugDescription: "panes and layout differ")
        }
    }
}

/// The tabs that work in one checkout of a project. There is one for each project now; it is a
/// level of its own so that worktrees can be added to the saved file.
struct CheckoutRecord: Codable, Equatable, Sendable {
    let path: String
    fileprivate(set) var tabs: [TabRecord] = []
    fileprivate(set) var activeTabID: UUID?

    fileprivate init(path: String) { self.path = path }
}

struct ProjectRecord: Codable, Equatable, Identifiable, Sendable {
    /// A folder or a `.code-workspace` file, spelled as in `ProjectList`.
    fileprivate(set) var path: String
    private var checkouts: [CheckoutRecord]
    /// The tabs closed last, for as long as Logos runs.
    fileprivate var closedTabs: [(index: Int, tab: TabRecord)] = []

    private enum CodingKeys: String, CodingKey { case path, checkouts }

    fileprivate init(path: String) {
        self.path = path
        checkouts = [CheckoutRecord(path: path)]
    }

    init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        path = try values.decode(String.self, forKey: .path)
        checkouts = try values.decode([CheckoutRecord].self, forKey: .checkouts)
        guard checkouts.count == 1, tabs.isEmpty || activeTab != nil else {
            throw DecodingError.dataCorruptedError(
                forKey: .checkouts, in: values,
                debugDescription: "one checkout expected, with an active tab")
        }
    }

    static func == (one: Self, other: Self) -> Bool {
        one.path == other.path && one.checkouts == other.checkouts
    }

    var id: String { path }
    var tabs: [TabRecord] { checkouts[0].tabs }
    var activeTab: TabRecord? { tabs.first { $0.id == checkouts[0].activeTabID } }

    fileprivate var checkout: CheckoutRecord {
        get { checkouts[0] }
        set { checkouts[0] = newValue }
    }
}

/// The projects, tabs and panes of one account (#152). This only keeps records: what runs in a
/// pane is up to `PaneSession`.
struct AccountSessions: Codable, Equatable, Sendable {
    private(set) var projects: [ProjectRecord] = []
    private var activeProjectPath: String?

    private static let reopenableTabs = 20

    init() {}

    var activeProject: ProjectRecord? { projects.first { $0.path == activeProjectPath } }
    /// What was read from a file can name an active project that is not there.
    var isConsistent: Bool {
        Set(projects.map(\.path)).count == projects.count
            && activeProjectPath == projects.first { $0.path == activeProjectPath }?.path
            && (activeProjectPath != nil || projects.isEmpty)
    }
    var activeTab: TabRecord? { activeProject?.activeTab }
    var activePane: PaneRecord? { activeTab?.activePane }
    var panes: [PaneRecord] { projects.flatMap(\.tabs).flatMap(\.panes) }

    /// The project with this pane in one of its tabs.
    func projectPath(of pane: UUID) -> String? {
        projects.first { $0.tabs.contains { $0.panes.contains { $0.id == pane } } }?.path
    }

    /// Also finds the panes of closed tabs.
    func pane(_ id: UUID) -> PaneRecord? {
        panes.first { $0.id == id }
            ?? projects.flatMap(\.closedTabs).flatMap(\.tab.panes).first { $0.id == id }
    }

    // MARK: Projects

    /// Makes this the active project.
    mutating func open(_ path: String) {
        if !projects.contains(where: { $0.path == path }) {
            projects.append(ProjectRecord(path: path))
        }
        activeProjectPath = path
    }

    /// Uses the spelling of the list for a folder that has several, through links for example.
    mutating func respell(as listed: String) {
        let real = RealPath.of(listed)
        guard !projects.contains(where: { $0.path == listed }),
              let index = projects.firstIndex(where: { RealPath.of($0.path) == real })
        else { return }
        if activeProjectPath == projects[index].path { activeProjectPath = listed }
        projects[index].path = listed
    }

    mutating func remove(project path: String) {
        projects.removeAll { $0.path == path }
        if activeProjectPath == path { activeProjectPath = projects.first?.path }
    }

    // MARK: Tabs

    /// - Parameter folder: Where `claude` works, when that is not the project itself.
    @discardableResult
    mutating func addTab(in path: String, folder: String? = nil) -> UUID {
        open(path)
        let tab = TabRecord(folder: folder ?? path)
        changeActiveProject {
            $0.checkout.tabs.append(tab)
            $0.checkout.activeTabID = tab.id
        }
        return tab.id
    }

    mutating func select(tab: UUID) {
        guard let index = projectIndex(of: tab) else { return }
        activeProjectPath = projects[index].path
        projects[index].checkout.activeTabID = tab
    }

    mutating func selectTab(number: Int) {
        guard let tabs = activeProject?.tabs, tabs.indices.contains(number - 1) else { return }
        select(tab: tabs[number - 1].id)
    }

    mutating func selectTab(offset: Int) {
        guard let project = activeProject,
              let index = project.tabs.firstIndex(where: { $0.id == project.activeTab?.id })
        else { return }
        let count = project.tabs.count
        select(tab: project.tabs[(index + offset % count + count) % count].id)
    }

    mutating func rename(tab: UUID, to name: String) {
        change(tab: tab) { $0.name = name.trimmed }
    }

    /// - Parameter index: Where the tab is afterwards.
    mutating func move(tab: UUID, to index: Int) {
        guard let project = projectIndex(of: tab),
              let from = projects[project].tabs.firstIndex(where: { $0.id == tab })
        else { return }
        let moved = projects[project].checkout.tabs.remove(at: from)
        let last = projects[project].tabs.count
        projects[project].checkout.tabs.insert(moved, at: min(max(index, 0), last))
    }

    mutating func close(tab: UUID) {
        guard let project = projectIndex(of: tab),
              let index = projects[project].tabs.firstIndex(where: { $0.id == tab })
        else { return }
        let closed = projects[project].checkout.tabs.remove(at: index)
        projects[project].closedTabs.append((index, closed))
        projects[project].closedTabs = projects[project].closedTabs.suffix(Self.reopenableTabs)
        if projects[project].checkout.activeTabID == tab {
            let tabs = projects[project].tabs
            projects[project].checkout.activeTabID = tabs.indices.contains(index)
                ? tabs[index].id : tabs.last?.id
        }
    }

    /// Reopens the tab of the active project that was closed last.
    @discardableResult
    mutating func reopenTab() -> TabRecord? {
        guard let (index, tab) = activeProject?.closedTabs.last else { return nil }
        changeActiveProject {
            $0.closedTabs.removeLast()
            $0.checkout.tabs.insert(tab, at: min(index, $0.tabs.count))
            $0.checkout.activeTabID = tab.id
        }
        return tab
    }

    // MARK: Panes

    mutating func split(_ side: PaneLayout.Side) { changeActiveTab { $0.split(side) } }
    mutating func toggleFill() { changeActiveTab { $0.toggleFill() } }
    mutating func equalize() { changeActiveTab { $0.equalize() } }

    mutating func moveBorder(_ border: UUID, to position: Double) {
        changeActiveTab { $0.moveBorder(border, to: position) }
    }

    /// Also shows the tab of the pane.
    mutating func activate(pane: UUID) {
        guard let tab = tab(of: pane) else { return }
        select(tab: tab.id)
        changeActiveTab { $0.activate(pane) }
    }

    mutating func movePane(offset: Int) {
        guard let tab = activeTab else { return }
        let next = offset > 0
            ? tab.layout.pane(after: tab.activePaneID) : tab.layout.pane(before: tab.activePaneID)
        if let next { activate(pane: next) }
    }

    mutating func movePane(_ direction: PaneLayout.Direction) {
        guard let tab = activeTab, let next = tab.layout.pane(direction, of: tab.activePaneID)
        else { return }
        activate(pane: next)
    }

    /// Closes the tab with its last pane.
    mutating func close(pane: UUID) {
        guard let tab = tab(of: pane) else { return }
        if tab.panes.count == 1 {
            close(tab: tab.id)
        } else {
            change(tab: tab.id) { $0.close(pane) }
        }
    }

    /// Also reaches the panes of closed tabs, whose `claude` can still report when it ends.
    mutating func update(pane: UUID, _ change: (inout PaneRecord) -> Void) {
        if let tab = tab(of: pane) { return self.change(tab: tab.id) { $0.update(pane, change) } }
        for project in projects.indices {
            for index in projects[project].closedTabs.indices {
                projects[project].closedTabs[index].tab.update(pane, change)
            }
        }
    }

    // MARK: Lookup

    var canReopenTab: Bool { activeProject?.closedTabs.isEmpty == false }

    func tab(of pane: UUID) -> TabRecord? {
        projects.lazy.flatMap(\.tabs).first { $0.panes.contains { $0.id == pane } }
    }

    private func projectIndex(of tab: UUID) -> Int? {
        projects.firstIndex { $0.tabs.contains { $0.id == tab } }
    }

    private mutating func change(tab: UUID, _ change: (inout TabRecord) -> Void) {
        guard let project = projectIndex(of: tab),
              let index = projects[project].tabs.firstIndex(where: { $0.id == tab })
        else { return }
        change(&projects[project].checkout.tabs[index])
    }

    private mutating func changeActiveTab(_ change: (inout TabRecord) -> Void) {
        if let tab = activeTab { self.change(tab: tab.id, change) }
    }

    private mutating func changeActiveProject(_ change: (inout ProjectRecord) -> Void) {
        guard let index = projects.firstIndex(where: { $0.path == activeProjectPath }) else { return }
        change(&projects[index])
    }
}

private extension String {
    /// `nil` when only white space is left.
    var trimmed: String? {
        let text = trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? nil : text
    }
}
