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
    let onOpen: () -> Void

    @FocusedValue(\.sessionWindow) private var window

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            item(.newTab)
            Button("Open Workspace…") { open { OpenPanel.chooseProject(for: $0, in: store) } }
                .keyboardShortcut("o")
                .disabled(window?.accountId == nil)
            OpenProjectMenu(store: store) { project in
                open { store.openProject(at: project.path, in: $0) }
            }
            .disabled(window?.accountId == nil)
            NewWindowForAccountMenu(accountManager: accounts)
        }
        CommandGroup(replacing: .saveItem) {
            item(.closePane)
            item(.closeWindow)
            item(.reopenTab)
        }
        CommandMenu("Session") {
            item(.renameTab)
            Divider()
            item(.splitRight)
            item(.splitDown)
            item(.fillTab)
            item(.equalPanes)
            Divider()
            item(.nextPane)
            item(.previousPane)
            item(.focusLeft)
            item(.focusRight)
            item(.focusUp)
            item(.focusDown)
            Divider()
            item(.nextTab)
            item(.previousTab)
            ForEach(SessionCommand.tabs, id: \.self) { item($0) }
        }
    }

    private func item(_ command: SessionCommand) -> some View {
        SessionMenuItem(command: command, store: store, window: window)
    }

    private func open(_ action: (String) -> Void) {
        guard let account = window?.accountId else { return }
        onOpen()
        action(account)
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
    let onOpen: (Project) -> Void

    var body: some View {
        Menu("Open Project") {
            ForEach(store.projects.projects) { project in
                Button(project.name) { onOpen(project) }
                    .help(project.path)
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
    static func chooseProject(for account: String, in store: SessionStore) {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = true          // #96: allow a .code-workspace file too
        panel.allowsMultipleSelection = false
        // Restrict file selection to `.code-workspace`; folders stay choosable.
        if let codeWorkspace = UTType(filenameExtension: "code-workspace") {
            panel.allowedContentTypes = [.folder, codeWorkspace]
        }
        if panel.runModal() == .OK, let url = panel.url {
            store.openProject(at: url.path, in: account)
        }
    }
}
