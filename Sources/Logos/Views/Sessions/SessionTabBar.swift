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
    @Environment(WindowAccountSelection.self) private var window

    var body: some View {
        HStack(spacing: 6) {
            if window.renaming == .init(tab: tab.id, place: .tabBar) {
                SessionNameEditor(tab: tab, account: account)
            } else {
                SessionLabel(tab: tab)
                    .frame(maxWidth: 220, alignment: .leading)
                    .fixedSize(horizontal: true, vertical: false)
                    // A button could not be dragged. VoiceOver needs one all the same.
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(isActive ? [.isButton, .isSelected] : .isButton)
                    .accessibilityAction { store.select(tab, of: account) }
                    .accessibilityAction(named: "Rename") {
                        window.renaming = .init(tab: tab.id, place: .tabBar)
                    }
            }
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
        .onTapGesture { store.select(tab, of: account) }
        .modifier(SessionActions(tab: tab, account: account, place: .tabBar))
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

/// What can be done with a tab besides selecting it, in the tab bar and in the sidebar.
struct SessionActions: ViewModifier {
    let tab: TabRecord
    let account: String
    let place: WindowAccountSelection.Place

    @Environment(SessionStore.self) private var store
    @Environment(WindowAccountSelection.self) private var window

    func body(content: Content) -> some View {
        content
            .contextMenu {
                Button("Rename…") { window.renaming = .init(tab: tab.id, place: place) }
                Button("Close") { SessionClosing.close(tab: tab, of: account, in: store) }
            }
    }
}

/// Whether `claude` runs, and the name of the tab.
struct SessionLabel: View {
    let tab: TabRecord

    @Environment(SessionStore.self) private var store

    var body: some View {
        HStack(spacing: 6) {
            RunningSign(runs: store.isRunning(anyOf: tab.layout.paneIDs))
            Text(tab.title)
                .font(.caption)
                .lineLimit(1)
                .truncationMode(.tail)
        }
    }
}

/// Stands in the place of the label while the user changes the name.
struct SessionNameEditor: View {
    let tab: TabRecord
    let account: String

    @Environment(SessionStore.self) private var store
    @Environment(WindowAccountSelection.self) private var window

    var body: some View {
        HStack(spacing: 6) {
            RunningSign(runs: store.isRunning(anyOf: tab.layout.paneIDs))
            SessionNameField(name: tab.title, onEnd: end)
        }
    }

    private func end(_ name: String?) {
        // An unchanged title of the terminal does not become a name.
        if let name, name != tab.title { store.change(account) { $0.rename(tab: tab.id, to: name) } }
        window.renaming = nil
        // Of the tab that is shown, which need not be this one.
        guard let shown = store.sessions(of: account).activePane else { return }
        store.session(for: shown.id, of: account).requestFocus()
    }
}

private struct RunningSign: View {
    let runs: Bool

    var body: some View {
        Image(systemName: runs ? "circle.fill" : "circle")
            .font(.system(size: 7))
            .foregroundStyle(runs ? .green : .secondary)
            .accessibilityLabel(runs ? Text("Running") : Text("Not running"))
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
