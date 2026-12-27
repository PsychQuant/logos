import SwiftUI

/// What stands in a pane, or in place of all panes, when there is no terminal to show.
struct PaneMessage<Actions: View>: View {
    let systemImage: String
    var tint: Color = .yellow
    let title: Text
    var detail: Text?
    @ViewBuilder let actions: Actions

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: systemImage)
                .font(.system(size: 34))
                .foregroundStyle(tint)
                .accessibilityHidden(true)
            title
                .font(.headline)
                .foregroundStyle(.white)
            if let detail {
                detail
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.7))
            }
            // A split pane can be narrower than its buttons.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) { actions }
                VStack(spacing: 8) { actions }
            }
        }
        .multilineTextAlignment(.center)
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black.opacity(0.88))
    }
}

/// Brief in practice, but never zero: the gateway of the account starts and is probed before
/// `claude` may start.
struct PaneStartingView: View {
    var body: some View {
        VStack(spacing: 10) {
            ProgressView()
            Text("Starting…")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black.opacity(0.88))
        .accessibilityIdentifier("logos.gateway.resolving")
    }
}

struct PaneElsewhereView: View {
    let onShowHere: () -> Void

    var body: some View {
        PaneMessage(
            systemImage: "macwindow.on.rectangle", tint: .secondary,
            title: Text("This session is shown in another window")
        ) {
            Button("Show Here", action: onShowHere)
        }
    }
}

struct PaneEndedView: View {
    let session: PaneSession
    let isActive: Bool

    var body: some View {
        PaneMessage(
            systemImage: isAbnormal ? "exclamationmark.triangle.fill" : "checkmark.circle.fill",
            tint: isAbnormal ? .orange : .green,
            title: Self.title(of: session.sessionState)
        ) {
            Button("Continue Conversation", systemImage: "arrow.clockwise") {
                session.restart(.continuing)
            }
            .buttonStyle(.borderedProminent)
            // Return continues (Ghostty "press a key"), in one pane only.
            .keyboardShortcut(isActive ? .defaultAction : nil)
            .accessibilityIdentifier("logos.terminal.restart")  // #24 XCUITest query
            Button("New Conversation") { session.restart(.anew) }
            ClosePaneButton(session: session)
                .keyboardShortcut(isActive ? .cancelAction : nil)
        }
    }

    static func title(of state: TerminalSessionState) -> Text {
        state.isAbnormal
            ? Text("claude ended unexpectedly (\(state.exitCode.map(String.init) ?? "signal"))")
            : Text("claude ended")
    }

    private var isAbnormal: Bool { session.sessionState.isAbnormal }
}

struct PaneProblemView: View {
    let session: PaneSession
    let problem: PaneSession.Problem

    var body: some View {
        PaneMessage(systemImage: "exclamationmark.triangle.fill", title: title, detail: detail) {
            if problem == .noProgram {
                Link("Install Instructions",
                     destination: URL(string: "https://docs.claude.com/en/docs/claude-code/")!)
            }
            if offersNewConversation {
                Button("New Conversation") { session.restart(.anew) }
                    .buttonStyle(.borderedProminent)
            }
            if problem != .conversationIsGone {
                Button("Try Again") { session.restart(.continuing) }
            }
            ClosePaneButton(session: session)
        }
        .accessibilityIdentifier("logos.pane.problem")
        .onChange(of: problem == .noProgram ? session.program : nil) { _, program in
            if let program, FileManager.default.isExecutableFile(atPath: program) {
                session.restart(.continuing)
            }
        }
    }

    private var offersNewConversation: Bool {
        problem == .conversationIsGone || problem == .conversationIsOpen
    }

    private var title: Text {
        switch problem {
        case .noProgram: Text("claude CLI not found")
        case .noAccount: Text("This account no longer exists")
        case .noAccountFolder: Text("The folder of this account could not be prepared")
        case .folderIsGone: Text("The folder does not exist")
        case .conversationIsGone: Text("The conversation no longer exists")
        case .conversationIsOpen: Text("This conversation is open in another pane")
        case .gateway: Text("Gateway required but unavailable")
        case .notStarted: Text("claude could not be started")
        case .predecessorRuns: Text("The last claude in this pane could not be ended")
        }
    }

    private var detail: Text? {
        switch problem {
        case .noProgram:
            Text("Install Claude Code and ensure 'claude' is in your $PATH, or set the path explicitly in Settings → Advanced.")
        case .noAccount, .noAccountFolder, .notStarted: nil
        case .folderIsGone: Text("It may have been moved or deleted, or its disk is not connected.")
        case .conversationIsGone:
            Text("claude has no record of it any more. It deletes conversations that were not used for a while.")
        case .predecessorRuns: Text("Another one can start when it is gone.")
        case .conversationIsOpen: Text("Two copies would lose each other's messages.")
        // Fail-closed: this account has a custom upstream, so running direct would send requests
        // somewhere the operator did not direct them.
        case .gateway(let reason): Text(reason)
        }
    }
}

private struct ClosePaneButton: View {
    let session: PaneSession
    @Environment(SessionStore.self) private var store

    var body: some View {
        Button("Close", role: .cancel) {
            SessionClosing.close(pane: session.id, of: session.accountID, in: store)
        }
        .accessibilityIdentifier("logos.terminal.close")  // #24 XCUITest query
    }
}
