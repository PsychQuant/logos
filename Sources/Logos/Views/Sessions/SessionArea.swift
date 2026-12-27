import LogoSwitch
import SwiftUI

/// The tabs and panes of the project that is shown.
struct SessionArea: View {
    @Environment(SessionStore.self) private var store
    @Environment(AccountManager.self) private var accounts
    @Environment(WindowAccountSelection.self) private var window

    var body: some View {
        if let account = WindowAccountResolver.resolve(
            selected: window.accountId, accounts: accounts.accounts)?.id {
            if let project = store.sessions(of: account).activeProject {
                VStack(spacing: 0) {
                    SessionTabBar(project: project, account: account)
                    Divider()
                    if let tab = project.activeTab {
                        SplitPanesView(tab: tab, account: account)
                            .id(tab.id)
                    } else {
                        PaneMessage(
                            systemImage: "terminal", tint: .secondary,
                            title: Text("No session in this project")
                        ) {
                            Button("New Session") { store.addTab(in: account) }
                                .buttonStyle(.borderedProminent)
                        }
                    }
                }
            } else {
                PaneMessage(
                    systemImage: "folder", tint: .secondary, title: Text("No project open"),
                    detail: Text("Open a folder to start a session in it.")
                ) {
                    Button("Open Folder…") { OpenPanel.chooseProject(for: account, in: store) }
                        .buttonStyle(.borderedProminent)
                }
            }
        } else {
            PaneMessage(
                systemImage: "person.crop.circle.badge.questionmark",
                title: Text("No active account"),
                detail: Text("Add an account from the status bar (👤) to get started.")
            ) { EmptyView() }
        }
    }
}

/// The status bar about the active pane.
struct SessionStatusBar: View {
    @Environment(SessionStore.self) private var store
    @Environment(WindowAccountSelection.self) private var window
    /// Shown while no pane is active.
    @State private var nothing = SessionUsageModel(statusFile: nil, folder: nil)

    var body: some View {
        let account = window.accountId
        let pane = account.flatMap { store.sessions(of: $0).activePane?.id }
        let session = pane.flatMap { pane in account.map { store.session(for: pane, of: $0) } }
        StatusBarView()
            .environment(session?.usage ?? nothing)
    }
}

/// Tells once what went wrong with the sessions.
struct SessionNoticeBanner: View {
    @Environment(SessionStore.self) private var store

    var body: some View {
        if let notice = store.notices.first {
            HStack(spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                Text(notice)
                    .font(.caption)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Button("Dismiss", systemImage: "xmark.circle.fill") { store.dismissNotice() }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
            }
            .bannerStyle(material: .thinMaterial)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .accessibilityIdentifier("logos.sessions.notice")
        }
    }
}
