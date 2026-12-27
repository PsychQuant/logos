import AppKit
import LogoSwitch
import SwiftUI
import UniformTypeIdentifiers

extension FocusedValues {
    /// The front window, if it shows sessions.
    @Entry var sessionWindow: WindowAccountSelection?
}

struct SessionMenus: Commands {
    let store: SessionStore
    let accounts: AccountManager
    /// The sidebar then shows the projects.
    let onOpen: () -> Void

    @FocusedValue(\.sessionWindow) private var window

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            SessionMenuItems(groups: SessionCommand.opening, store: store, window: window)
            Button("Open Workspace…") {
                guard let account = window?.accountId else { return }
                if OpenPanel.chooseProject(for: account, in: store) { onOpen() }
            }
                .keyboardShortcut("o")
                .disabled(window?.accountId == nil)
            OpenProjectMenu(store: store, canOpen: window?.accountId != nil) { project in
                guard let account = window?.accountId else { return }
                store.openProject(at: project.path, in: account)
                onOpen()
            }
            NewWindowForAccountMenu(accountManager: accounts)
        }
        CommandGroup(replacing: .saveItem) {
            SessionMenuItems(groups: SessionCommand.closing, store: store, window: window)
        }
        CommandMenu("Session") {
            SessionMenuItems(groups: SessionCommand.arranging, store: store, window: window)
        }
    }
}

/// Commands of a menu, with a line between the groups.
struct SessionMenuItems: View {
    let groups: [[SessionCommand]]
    let store: SessionStore
    let window: WindowAccountSelection?

    var body: some View {
        ForEach(groups, id: \.self) { group in
            if group != groups.first { Divider() }
            ForEach(group, id: \.self) { SessionMenuItem(command: $0, store: store, window: window) }
        }
    }
}

/// A view of its own, so that it follows the store.
private struct SessionMenuItem: View {
    let command: SessionCommand
    let store: SessionStore
    let window: WindowAccountSelection?

    var body: some View {
        Button(command.title) { command.perform(in: store, window) }
            .keyboardShortcut(command.shortcut)
            .disabled(!command.isAvailable(in: store, window))
    }
}

/// The saved projects (#130), opened the same way "Open Workspace…" opens a folder.
struct OpenProjectMenu: View {
    let store: SessionStore
    /// Opening needs an account, because the sessions belong to one.
    let canOpen: Bool
    let onOpen: (Project) -> Void

    var body: some View {
        Menu("Open Project") {
            ForEach(store.projects.projects) { project in
                Button(project.name) { onOpen(project) }
                    .help(project.path)
                    .disabled(!canOpen)
            }
            Divider()
            Menu("Remove from List") {
                ForEach(store.projects.projects) { project in
                    Button(project.name) { SessionClosing.remove(project: project, in: store) }
                }
            }
            .disabled(store.projects.projects.isEmpty)
        }
    }
}

@MainActor
enum OpenPanel {
    /// - Returns: Whether something was chosen.
    @discardableResult
    static func chooseProject(for account: String, in store: SessionStore) -> Bool {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = true          // #96: allow a .code-workspace file too
        panel.allowsMultipleSelection = false
        // Restrict file selection to `.code-workspace`; folders stay choosable.
        if let codeWorkspace = UTType(filenameExtension: "code-workspace") {
            panel.allowedContentTypes = [.folder, codeWorkspace]
        }
        guard panel.runModal() == .OK, let url = panel.url else { return false }
        store.openPicked(url.path, in: account)
        return true
    }
}
