import SwiftUI

/// The tabs of the project that is shown.
struct SessionTabBar: View {
    let project: ProjectRecord
    let account: String

    @Environment(SessionStore.self) private var store

    var body: some View {
        HStack(spacing: 0) {
            ScrollViewReader { scroll in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 0) {
                        ForEach(project.tabs) { tab in
                            SessionTab(tab: tab, account: account, isActive: tab.id == project.activeTab?.id)
                                .id(tab.id)
                        }
                    }
                }
                .onChange(of: project.activeTab?.id) { _, id in
                    if let id { scroll.scrollTo(id) }
                }
            }
            Button("New Session", systemImage: "plus") { store.addTab(in: account) }
                .labelStyle(.iconOnly)
                .buttonStyle(.plain)
                .padding(.horizontal, 10)
                .help("New session (⌘T)")
                .accessibilityIdentifier("logos.sessions.new")
        }
        .frame(height: 30)
        .background(Color(nsColor: .windowBackgroundColor))
    }
}

private struct SessionTab: View {
    let tab: TabRecord
    let account: String
    let isActive: Bool

    @Environment(SessionStore.self) private var store

    var body: some View {
        HStack(spacing: 6) {
            SessionLabel(tab: tab, account: account)
                .frame(maxWidth: 220, alignment: .leading)
                .fixedSize(horizontal: true, vertical: false)
            Button("Close", systemImage: "xmark") {
                SessionClosing.close(tab: tab, of: account, in: store)
            }
            .labelStyle(.iconOnly)
            .font(.system(size: 9))
            .buttonStyle(.plain)
            .opacity(0.6)
            .accessibilityIdentifier("logos.sessions.tabClose")
        }
        .padding(.horizontal, 10)
        .frame(maxHeight: .infinity)
        .background(Color.accentColor.opacity(isActive ? 0.15 : 0))
        .overlay(alignment: .bottom) {
            Rectangle().fill(Color.accentColor).frame(height: 2).opacity(isActive ? 1 : 0)
        }
        .contentShape(.rect)
        .modifier(SessionActions(tab: tab, account: account))
        .draggable(tab.id.uuidString)
        .dropDestination(for: String.self) { items, _ in drop(items) }
        .accessibilityIdentifier("logos.sessions.tab")
    }

    /// Puts the dragged tab in the place of this one.
    private func drop(_ items: [String]) -> Bool {
        let tabs = store.sessions(of: account).activeProject?.tabs ?? []
        guard let dragged = items.first.flatMap(UUID.init(uuidString:)),
              tabs.contains(where: { $0.id == dragged }),
              let index = tabs.firstIndex(where: { $0.id == tab.id })
        else { return false }
        store.change(account) { $0.move(tab: dragged, to: index) }
        return true
    }
}

/// What a tab does when it is clicked, in the tab bar and in the sidebar.
struct SessionActions: ViewModifier {
    let tab: TabRecord
    let account: String

    @Environment(SessionStore.self) private var store
    @Environment(WindowAccountSelection.self) private var window

    func body(content: Content) -> some View {
        content
            .onTapGesture {
                store.change(account) { $0.select(tab: tab.id) }
                store.session(for: tab.activePaneID, of: account).requestFocus()
            }
            .contextMenu {
                Button("Rename…") {
                    store.change(account) { $0.select(tab: tab.id) }
                    window.renamingTab = tab.id
                }
                Button("Close") { SessionClosing.close(tab: tab, of: account, in: store) }
            }
            .accessibilityAddTraits(.isButton)
    }
}

/// Whether `claude` runs, and the name of the tab, which can be edited in place.
struct SessionLabel: View {
    let tab: TabRecord
    let account: String

    @Environment(SessionStore.self) private var store
    @Environment(WindowAccountSelection.self) private var window

    var body: some View {
        let session = store.session(for: tab.activePaneID, of: account)
        let title = tab.title(fromTerminal: session.title)
        let runs = store.isRunning(anyOf: tab.layout.paneIDs)
        HStack(spacing: 6) {
            Image(systemName: runs ? "circle.fill" : "circle")
                .font(.system(size: 7))
                .foregroundStyle(runs ? .green : .secondary)
                .accessibilityLabel(runs ? Text("Running") : Text("Not running"))
            if window.renamingTab == tab.id {
                SessionNameField(name: title) { name in
                    // An unchanged title of the terminal does not become a name.
                    if let name, name != title { store.change(account) { $0.rename(tab: tab.id, to: name) } }
                    window.renamingTab = nil
                    session.requestFocus()
                }
            } else {
                Text(title)
                    .font(.caption)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
        }
    }
}

private struct SessionNameField: View {
    /// `nil` when the user gave up.
    let onEnd: (String?) -> Void
    @State private var name: String
    @State private var hasEnded = false
    @FocusState private var isFocused: Bool

    init(name: String, onEnd: @escaping (String?) -> Void) {
        self.onEnd = onEnd
        _name = State(initialValue: name)
    }

    var body: some View {
        TextField("Name", text: $name)
            .textFieldStyle(.plain)
            .font(.caption)
            .frame(width: 140)
            .focused($isFocused)
            .onAppear { isFocused = true }
            .onSubmit { end(name) }
            .onExitCommand { end(nil) }
            .onChange(of: isFocused) { _, focused in
                if !focused { end(name) }
            }
            .accessibilityIdentifier("logos.sessions.name")
    }

    /// Return also takes the focus away, which must not end it twice.
    private func end(_ name: String?) {
        guard !hasEnded else { return }
        hasEnded = true
        onEnd(name)
    }
}
