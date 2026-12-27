import LogoSwitch
import SwiftUI

/// One pane: its terminal, or why there is none.
struct PaneView: View {
    let session: PaneSession
    let isActive: Bool
    /// Whether there are other panes to tell the active one from.
    let marksActive: Bool

    @Environment(WindowAccountSelection.self) private var window

    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay {
                if marksActive && isActive {
                    Rectangle().strokeBorder(Color.accentColor.opacity(0.7)).allowsHitTesting(false)
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("logos.pane")
            .onAppear { session.show(in: window.id) }
            .onDisappear { session.hide(in: window.id) }
            // The window that had the terminal does not need it any more.
            .onChange(of: session.window) { _, holder in
                if holder == nil { session.show(in: window.id) }
            }
    }

    @ViewBuilder
    private var content: some View {
        switch session.state {
        case .idle, .starting, .closed:
            PaneStartingView()
        case .stopped(let problem):
            PaneProblemView(session: session, problem: problem)
        case .running, .ended:
            if session.window != window.id {
                PaneElsewhereView { session.show(in: window.id) }
            } else if let terminal = session.terminal {
                RunningPaneView(session: session, terminal: terminal, isActive: isActive)
            } else {
                // It was ended before it had started.
                PaneEndedView(session: session, isActive: isActive)
            }
        }
    }
}

private struct RunningPaneView: View {
    let session: PaneSession
    let terminal: any PaneTerminal
    let isActive: Bool

    @Environment(TerminalConfig.self) private var config
    @Environment(AccountManager.self) private var accounts
    @Environment(\.colorScheme) private var colorScheme
    /// Decides what an automatic Option key does (#130).
    @State private var keyboardLayoutID = KeyboardLayout.currentID()

    var body: some View {
        let appearance = ResolvedTerminalAppearance(
            config.appearance, isLight: colorScheme == .light, keyboardLayoutID: keyboardLayoutID)
        VStack(spacing: 0) {
            // Fail-open: claude works, but unpaced and invisible to rate-limit telemetry.
            if session.isUnpaced {
                GatewayUnavailableBanner(
                    reason: "No gateway is running for this account. Requests go direct and are not paced.",
                    isBlocking: false)
            }
            if session.sharesConversation {
                SharedConversationBanner { session.dismissSharing() }
            }
            TerminalHost(
                terminal: terminal, appearance: appearance, isActive: isActive,
                focusRequests: session.focusRequests)
                // #109: window padding. The gutter has the THEME background, so it cannot be told
                // from the terminal's own.
                .padding(.horizontal, config.paddingX)
                .padding(.vertical, config.paddingY)
                .background(Color(nsColor: NSColor(hex: appearance.colors.background) ?? .black))
        }
        .overlay {
            if session.state == .ended { PaneEndedView(session: session, isActive: isActive) }
        }
        // #27: the XCUITest runner cannot kill claude's child, so a UI test drives the exit
        // overlay with this. Inert in production.
        .overlay(alignment: .topLeading) {
            if CommandLine.arguments.contains("--ui-testing") {
                Button("⏚") { terminal.askToStop() }
                    .accessibilityIdentifier("logos.terminal.uitestTerminate")
                    .padding(6)
            }
        }
        // #29: passive re-auth nudge. The terminal stays usable so the user types `/login`
        // themselves; Logos never touches the token.
        .overlay(alignment: .top) {
            if session.sessionState.needsAuth {
                // #34, bug #4: also un-forces the account, so that the banner and the switcher
                // agree.
                AuthNeededBanner {
                    session.sessionState.dismissNeedsAuth()
                    accounts.acknowledgeReauth(session.accountID)
                }
            }
        }
        .onReceive(NotificationCenter.default.publisher(
            for: NSTextInputContext.keyboardSelectionDidChangeNotification)
        ) { _ in keyboardLayoutID = KeyboardLayout.currentID() }
    }
}

/// Logos starts no second `claude` in a conversation, but cannot keep the user from going there
/// inside `claude`.
private struct SharedConversationBanner: View {
    let onDismiss: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Label(
                "This conversation is open in another pane too. The two lose each other's messages.",
                systemImage: "exclamationmark.triangle.fill")
                .font(.caption)
            Spacer(minLength: 8)
            Button("Dismiss", action: onDismiss)
                .buttonStyle(.plain)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .bannerStyle()
        .accessibilityIdentifier("logos.pane.sharedConversation")
    }
}

/// #29: PASSIVE BY DESIGN — it only tells the user to type `/login`; the genuine `claude` owns the
/// whole auth lifecycle. Keeps Logos a first-party host, not a third-party auth client.
private struct AuthNeededBanner: View {
    let onDismiss: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "person.crop.circle.badge.exclamationmark")
                .foregroundStyle(.orange)
            VStack(alignment: .leading, spacing: 2) {
                Text("This account isn't signed in")
                    .font(.subheadline)
                    .fontWeight(.semibold)
                Text("Type `/login` in the terminal to authenticate with Claude.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            Button("Dismiss", action: onDismiss)
                .buttonStyle(.plain)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .bannerStyle()
        .padding(8)
        .accessibilityIdentifier("logos.terminal.authBanner")
    }
}
