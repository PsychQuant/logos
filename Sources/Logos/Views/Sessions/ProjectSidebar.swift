import LogoSwitch
import SwiftUI

/// The projects, with the sessions this account has in them.
struct ProjectSidebar: View {
    @Environment(SessionStore.self) private var store
    @Environment(WindowAccountSelection.self) private var window

    var body: some View {
        if let account = window.accountId {
            let sessions = store.sessions(of: account)
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(store.shownProjects(of: account)) { project in
                        ProjectSection(
                            project: project,
                            tabs: sessions.projects.first { $0.path == project.path }?.tabs ?? [],
                            activeTab: sessions.activeTab?.id,
                            isActive: sessions.activeProject?.path == project.path,
                            account: account)
                    }
                    Button("Add Project…", systemImage: "plus") {
                        OpenPanel.chooseProject(for: account, in: store)
                    }
                    .buttonStyle(.plain)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)
                    .accessibilityIdentifier("logos.sidebar.addProject")
                }
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        } else {
            ScrollView { ProjectSidebarList(projects: store.projects.projects, store: store) }
        }
    }
}

struct ProjectOrderButtons: View {
    let project: Project
    let store: SessionStore

    var body: some View {
        let index = store.projects.projects.firstIndex { $0.path == project.path }
        Button("Move Up") { store.moveProject(at: project.path, by: -1) }
            .disabled(index == nil || index == 0)
        Button("Move Down") { store.moveProject(at: project.path, by: 1) }
            .disabled(index == nil || index == store.projects.projects.count - 1)
    }
}

/// The projects without sessions, which belong to an account.
struct ProjectSidebarList: View {
    let projects: [Project]
    let store: SessionStore

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(projects) { project in
                Label(project.name, systemImage: "folder")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .help(project.path)
                    .contextMenu {
                        ProjectOrderButtons(project: project, store: store)
                        Divider()
                        Button("Remove from List") { SessionClosing.remove(project: project, in: store) }
                    }
                    .padding(.horizontal, 8)
            }
        }
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct ProjectSection: View {
    let project: Project
    let tabs: [TabRecord]
    let activeTab: UUID?
    let isActive: Bool
    let account: String

    @Environment(SessionStore.self) private var store

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            HStack(spacing: 4) {
                // Not a button, which would keep the mouse and could not be dragged.
                Label(project.name, systemImage: "folder")
                    .font(.caption)
                    .fontWeight(isActive ? .bold : .semibold)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(.rect)
                    .onTapGesture(perform: open)
                    .help(project.path)
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(.isButton)
                    .accessibilityAction(.default, open)
                    .accessibilityAction(named: "Move Up") { store.moveProject(at: project.path, by: -1) }
                    .accessibilityAction(named: "Move Down") { store.moveProject(at: project.path, by: 1) }
                Button("New Session", systemImage: "plus", action: addSession)
                    .labelStyle(.iconOnly)
                    .buttonStyle(.plain)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .help("New session in \(project.name)")
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .contextMenu {
                Button("New Session", action: addSession)
                Divider()
                ProjectOrderButtons(project: project, store: store)
                Divider()
                Button("Remove from List") { SessionClosing.remove(project: project, in: store) }
            }
            .draggable(project.path)
            .dropDestination(for: String.self) { items, _ in drop(items) }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("logos.sidebar.project")

            ForEach(tabs) { tab in
                SidebarSession(
                    tab: tab, account: account, isActive: isActive && tab.id == activeTab)
            }
        }
    }

    private func open() { store.openProject(at: project.path, in: account) }

    /// The place in the list; `nil` for a project that is only shown for its sessions.
    private var index: Int? {
        store.projects.projects.firstIndex { $0.path == project.path }
    }

    /// Puts the dragged project in the place of this one.
    private func drop(_ items: [String]) -> Bool {
        guard let dragged = items.first, let index,
              store.projects.projects.contains(where: { $0.path == dragged })
        else { return false }
        store.moveProject(at: dragged, to: index)
        return true
    }

    /// Opening a project without a session makes one already.
    private func addSession() {
        let isEmpty = tabs.isEmpty
        store.openProject(at: project.path, in: account)
        if !isEmpty { store.addTab(in: account) }
    }
}

private struct SidebarSession: View {
    let tab: TabRecord
    let account: String
    let isActive: Bool

    @Environment(SessionStore.self) private var store
    @Environment(WindowAccountSelection.self) private var window

    var body: some View {
        if window.renaming == .init(tab: tab.id, place: .sidebar) {
            SessionNameEditor(tab: tab, account: account)
                .modifier(SidebarRow(isActive: isActive))
        } else {
            Button {
                store.select(tab, of: account)
            } label: {
                SessionLabel(tab: tab)
                    .modifier(SidebarRow(isActive: isActive))
            }
            .buttonStyle(.plain)
            .modifier(SessionActions(tab: tab, account: account, place: .sidebar))
            .accessibilityAddTraits(isActive ? .isSelected : [])
            .accessibilityAction(named: "Rename") {
                window.renaming = .init(tab: tab.id, place: .sidebar)
            }
            .accessibilityIdentifier("logos.sidebar.session")
        }
    }
}

private struct SidebarRow: ViewModifier {
    let isActive: Bool

    func body(content: Content) -> some View {
        content
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, 26)
            .padding(.trailing, 8)
            .padding(.vertical, 3)
            .background(Color.accentColor.opacity(isActive ? 0.2 : 0))
            .contentShape(.rect)
    }
}
