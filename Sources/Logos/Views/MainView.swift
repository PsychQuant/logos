import SwiftUI

/// The content of a window: the project its account has open, with the files of that project.
struct MainView: View {
    @Environment(SessionStore.self) private var store
    @Environment(WindowAccountSelection.self) private var window

    var body: some View {
        let account = window.accountId ?? ""
        let workspace = store.workspace(
            of: store.sessions(of: account).activeProject?.path, in: account)
        ProjectView(project: workspace.path)
            .environment(workspace.files)
            .environment(workspace.preview)
            .task(id: ObjectIdentifier(workspace)) { await workspace.load() }
    }
}

private struct ProjectView: View {
    let project: String?

    @Environment(WindowLayoutState.self) private var layout
    @Environment(ActivityBarSelection.self) private var activityBar
    @Environment(WorkspaceModel.self) private var workspace

    var body: some View {
        VStack(spacing: 0) {
            // Above the rest, not over it: the way to another project must stay open.
            SessionNoticeBanner()

            HStack(spacing: 0) {
                ActivityBarView()

                if activityBar.isVisible && !layout.isSidebarHidden {
                    SidebarView()
                        .frame(width: layout.sidebarWidth)

                    ResizableDivider(axis: .vertical) { delta in
                        layout.sidebarWidth = max(0, layout.sidebarWidth + delta)
                    }
                }

                MainAreaView(project: project)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .frame(maxHeight: .infinity)
            // #11: confine the loading indicator to the content area so it never
            // overlaps the status bar (previously attached to the outer VStack).
            .overlay {
                if workspace.isLoading {
                    ProgressView("Loading workspace…")
                        .padding(24)
                        .background(.thinMaterial)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                }
            }

            Divider()
            SessionStatusBar()
        }
        .overlay(alignment: .top) {
            // #9: surface load failures instead of a silent blank state.
            if let error = workspace.lastError {
                errorBanner(error.message)
            }
        }
        // #100: a workspace that opens brings back a sidebar that was dragged shut, which nothing
        // else would at launch. It observes the monotonic loadCount — not `roots` — so a
        // same-path reopen also fires. The panel stays the one the user chose (#152).
        .onChange(of: workspace.loadCount) { layout.revealSidebar() }
    }

    @ViewBuilder
    private func errorBanner(_ message: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
            Text(message)
                .font(.caption)
                .lineLimit(2)
            Spacer(minLength: 0)
            Button {
                workspace.clearError()
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .help("Dismiss")
        }
        .bannerStyle(material: .thinMaterial)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .transition(.move(edge: .top).combined(with: .opacity))
    }
}
