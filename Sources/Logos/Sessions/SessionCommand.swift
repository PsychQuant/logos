import AppKit
import SwiftUI

/// What the menus and shortcuts can do with the sessions of the front window. The shortcuts are
/// those of Orca (#152).
enum SessionCommand: Hashable {
    case newTab, closePane, closeWindow, reopenTab, renameTab
    case nextTab, previousTab, tab(Int)
    case splitRight, splitDown, fillTab, equalPanes
    case nextPane, previousPane, focusLeft, focusRight, focusUp, focusDown

    /// The commands that a menu shows together.
    typealias Group = [SessionCommand]

    /// In the File menu.
    static let opening: [Group] = [[.newTab]]
    static let closing: [Group] = [[.closePane, .closeWindow, .reopenTab]]
    /// The Session menu.
    static let arranging: [Group] = [
        [.renameTab], [.splitRight, .splitDown, .fillTab, .equalPanes],
        [.nextPane, .previousPane, .focusLeft, .focusRight, .focusUp, .focusDown],
        [.nextTab, .previousTab] + (1...9).map(SessionCommand.tab)
    ]
    static let all = (opening + closing + arranging).flatMap(\.self)

    var title: LocalizedStringKey {
        switch self {
        case .newTab: "New Session"
        case .closePane: "Close Session"
        case .closeWindow: "Close Window"
        case .reopenTab: "Reopen Closed Session"
        case .renameTab: "Rename…"
        case .nextTab: "Next Tab"
        case .previousTab: "Previous Tab"
        case .tab(let number): "Tab \(number)"
        case .splitRight: "Split Right"
        case .splitDown: "Split Down"
        case .fillTab: "Fill Tab with Pane"
        case .equalPanes: "Make Panes Equal"
        case .nextPane: "Next Pane"
        case .previousPane: "Previous Pane"
        case .focusLeft: "Pane on the Left"
        case .focusRight: "Pane on the Right"
        case .focusUp: "Pane Above"
        case .focusDown: "Pane Below"
        }
    }

    var shortcut: KeyboardShortcut? {
        switch self {
        case .newTab: KeyboardShortcut("t")
        case .closePane: KeyboardShortcut("w")
        case .closeWindow: KeyboardShortcut("w", modifiers: [.command, .shift])
        case .reopenTab: KeyboardShortcut("t", modifiers: [.command, .shift])
        case .renameTab: KeyboardShortcut("r")
        case .nextTab: KeyboardShortcut("]", modifiers: [.command, .shift])
        case .previousTab: KeyboardShortcut("[", modifiers: [.command, .shift])
        case .tab(let number):
            KeyboardShortcut(KeyEquivalent(Character("\(number)")), modifiers: .control)
        case .splitRight: KeyboardShortcut("d")
        case .splitDown: KeyboardShortcut("d", modifiers: [.command, .shift])
        case .fillTab: KeyboardShortcut(.return, modifiers: [.command, .shift])
        case .equalPanes: nil
        case .nextPane: KeyboardShortcut("]")
        case .previousPane: KeyboardShortcut("[")
        case .focusLeft: KeyboardShortcut(.leftArrow, modifiers: [.command, .option])
        case .focusRight: KeyboardShortcut(.rightArrow, modifiers: [.command, .option])
        case .focusUp: KeyboardShortcut(.upArrow, modifiers: [.command, .option])
        case .focusDown: KeyboardShortcut(.downArrow, modifiers: [.command, .option])
        }
    }

    /// - Parameter window: The front window, if it shows sessions.
    @MainActor
    func isAvailable(in store: SessionStore, _ window: WindowAccountSelection?) -> Bool {
        switch self {
        case .closePane, .closeWindow: return true
        default: break
        }
        guard let account = window?.accountId else { return false }
        let sessions = store.sessions(of: account)
        switch self {
        case .newTab: return sessions.activeProject != nil
        case .reopenTab: return sessions.canReopenTab
        case .tab(let number): return sessions.activeProject.map { number <= $0.tabs.count } ?? false
        case .fillTab, .equalPanes, .nextPane, .previousPane, .focusLeft, .focusRight, .focusUp,
             .focusDown:
            return (sessions.activeTab?.panes.count ?? 0) > 1
        default: return sessions.activeTab != nil
        }
    }

    @MainActor
    func perform(in store: SessionStore, _ window: WindowAccountSelection?) {
        if self == .closeWindow { return Self.closeFrontWindow() }
        guard let window, let account = window.accountId, let tab = store.sessions(of: account).activeTab
        else {
            switch self {
            case .closePane: Self.closeFrontWindow()
            case .newTab: window?.accountId.map { store.addTab(in: $0) }
            case .reopenTab: window?.accountId.map { store.change($0) { $0.reopenTab() } }
            default: break
            }
            return
        }
        switch self {
        case .closeWindow: break
        case .newTab: store.addTab(in: account)
        case .closePane: SessionClosing.close(pane: tab.activePaneID, of: account, in: store)
        case .reopenTab: store.change(account) { $0.reopenTab() }
        case .renameTab: window.renaming = .init(tab: tab.id, place: .tabBar)
        case .nextTab: store.change(account) { $0.selectTab(offset: 1) }
        case .previousTab: store.change(account) { $0.selectTab(offset: -1) }
        case .tab(let number): store.change(account) { $0.selectTab(number: number) }
        case .splitRight: store.change(account) { $0.split(.right) }
        case .splitDown: store.change(account) { $0.split(.down) }
        case .fillTab: store.change(account) { $0.toggleFill() }
        case .equalPanes: store.change(account) { $0.equalize() }
        case .nextPane: store.change(account) { $0.movePane(offset: 1) }
        case .previousPane: store.change(account) { $0.movePane(offset: -1) }
        case .focusLeft: store.change(account) { $0.movePane(.left) }
        case .focusRight: store.change(account) { $0.movePane(.right) }
        case .focusUp: store.change(account) { $0.movePane(.up) }
        case .focusDown: store.change(account) { $0.movePane(.down) }
        }
    }

    @MainActor
    private static func closeFrontWindow() {
        NSApplication.shared.keyWindow?.performClose(nil)
    }
}

/// Closing asks first when a `claude` runs in what is closed.
@MainActor
enum SessionClosing {

    typealias Ask = @MainActor (
        _ title: LocalizedStringResource, _ consequence: LocalizedStringResource,
        _ action: LocalizedStringResource
    ) -> Bool

    /// Not private for tests, which cannot answer an alert.
    static var ask: Ask = alert

    static func close(pane: UUID, of account: String, in store: SessionStore) {
        guard let tab = store.sessions(of: account).tab(of: pane) else { return }
        guard tab.panes.count > 1 else { return close(tab: tab, of: account, in: store) }
        confirm([pane], in: store, title: "Close this pane?",
                consequence: "claude is still running in it. The pane cannot be reopened.") {
            store.change(account) { $0.close(pane: pane) }
        }
    }

    static func close(tab: TabRecord, of account: String, in store: SessionStore) {
        confirm(tab.layout.paneIDs, in: store, title: "Close this session?",
                consequence: "claude is still running in it. You can reopen the tab with ⇧⌘T and continue the conversation.") {
            store.change(account) { $0.close(tab: tab.id) }
        }
    }

    static func remove(project: Project, in store: SessionStore) {
        let panes = store.panes(ofProject: project.path)
        let runs = store.isRunning(anyOf: panes)
        guard panes.isEmpty || ask(
            "Remove “\(project.name)” from the list?",
            runs
                ? "claude is still running in it, and its tabs will close in every account. The folder itself stays."
                : "Its tabs will close in every account. The folder itself stays.",
            "Remove")
        else { return }
        Task { await store.removeProject(at: project.path) }
    }

    private static func confirm(
        _ panes: [UUID], in store: SessionStore, title: LocalizedStringResource,
        consequence: LocalizedStringResource, _ action: () -> Void
    ) {
        if !store.isRunning(anyOf: panes) || ask(title, consequence, "Close") {
            action()
        }
    }

    private static func alert(
        _ title: LocalizedStringResource, _ consequence: LocalizedStringResource,
        _ action: LocalizedStringResource
    ) -> Bool {
        let alert = NSAlert()
        alert.messageText = String(localized: title)
        alert.informativeText = String(localized: consequence)
        alert.addButton(withTitle: String(localized: action))
        alert.addButton(withTitle: String(localized: "Cancel"))
        return alert.runModal() == .alertFirstButtonReturn
    }
}
