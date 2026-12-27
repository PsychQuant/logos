import AppKit
import Foundation
import LogoSwitch
import os

/// One `claude` in a terminal: starts it and reads along with what it prints, so that known
/// prompts get answered and a missing login is noticed.
@MainActor
final class PaneProcess {

    enum Start: Equatable {
        case started
        /// The app runs unit tests, where no `claude` may start (#78).
        case heldBack
        case noAccountFolder
        case failed
    }

    private let id = UUID()
    private let config: ClaudeProcessConfig
    private let terminal: any PaneTerminal
    private let engine: AutoHandleEngine
    private let accounts: AccountManager
    private let sessionState: TerminalSessionState
    private let isHostedUnitTesting: Bool
    private let parser = PatternParser()
    /// Opens the claude login OAuth URL natively (#17) — claude's own
    /// browser-open fails inside Logos's spawned-PTY launchd context.
    private var oauthDetector = OAuthURLDetector()
    /// Detects claude's unauthenticated signal (#29) to flip the passive
    /// re-auth banner. READ-ONLY — never touches the token.
    private var loginDetector = LoginPromptDetector()
    /// Reset-immune, bounded buffer that BOTH passive detectors scan (#30
    /// Item 1). The auto-handle engine still scans the `parser` buffer (which
    /// must keep resetting to avoid re-firing rules); feeding the detectors a
    /// buffer the reset never touches means a 401 / OAuth URL split across two
    /// chunks survives an interleaved `parser.reset()`.
    private var detectorBuffer = RollingTerminalBuffer()

    init(
        config: ClaudeProcessConfig,
        terminal: any PaneTerminal,
        engine: AutoHandleEngine,
        accounts: AccountManager,
        sessionState: TerminalSessionState,
        isHostedUnitTesting: Bool = HostedTestEnvironment.isHostedUnitTesting()
    ) {
        self.config = config
        self.terminal = terminal
        self.engine = engine
        self.accounts = accounts
        self.sessionState = sessionState
        self.isHostedUnitTesting = isHostedUnitTesting
    }

    func start() -> Start {
        // #78: in a host process running in-process unit tests, the production UI that reaches
        // this must NOT start the real claude child: a live privileged process inside
        // `xcodebuild test`, and the bystander crasher behind RendererAdoptionTests.
        if isHostedUnitTesting { return .heldBack }

        if let account = config.account {
            do {
                try accounts.materializeHomeTree(for: account)
            } catch {
                // bug #6: with a failed config dir, claude would start into a phantom
                // CLAUDE_CONFIG_DIR and ask for a login the user believes is done
                // (account id + error stay default-redacted, #22 D3).
                Log.terminal.error("failed to materialize config dir for account \(account.id): \(String(describing: error))")
                sessionState.markNeedsAuth()
                return .noAccountFolder
            }
        }

        terminal.onChunk = { [weak self] in self?.handleChunk($0) }
        guard terminal.start(config) else {
            Log.terminal.error("claude could not be started")
            return .failed
        }
        // Scalars only (#22): the executable, the environment and the conversation stay off the
        // log.
        Log.terminal.notice("spawned claude — args=\(self.config.arguments.count, privacy: .public) dangerous=\(self.config.arguments.contains(PermissionBypass.flag), privacy: .public) account=\(self.config.account != nil, privacy: .public)")
        return .started
    }

    /// Called for each chunk the subprocess emits. Append to parser
    /// buffer, ask engine if any rule matches, inject response if so.
    func handleChunk(_ bytes: [UInt8]) {
        guard let text = String(bytes: bytes, encoding: .utf8) else { return }
        let buffered = parser.append(text)
        // #30: feed the reset-immune detector buffer the raw chunk. The
        // passive detectors below scan this (not `buffered`), so an
        // auto-handle `parser.reset()` can't drop a split signal's first half.
        detectorBuffer.append(text)

        // #30/#31/#34: collapse the two passive-detector signals into ONE
        // decision per chunk via AuthCoordinator. Both detectors still run each
        // chunk (advancing their rising-edge state), but only the single
        // arbitrated decision acts — so a chunk holding both an authorize URL
        // AND a stale 401 can't clear-then-re-force (the flip-flop, bug #3:
        // OAuth-initiated strictly wins).
        let signals = AuthSignals(
            oauthURL: oauthDetector.detect(in: detectorBuffer.contents),
            live401: loginDetector.detect(in: detectorBuffer.contents)
        )
        switch AuthCoordinator.decide(signals) {
        case .reauthInProgress(let loginURL):
            // #17 fallback: claude's own browser-open can fail in Logos's
            // launchd PTY session, so open the authorize URL natively. The URL
            // stays <private> (a one-time secret); the public scalars surface a
            // truncated reassembly without leaking it. Re-auth INITIATED → clear
            // banner + un-force the active account. (This scrape path is slated
            // for retirement by the `claude auth login` Sign-in button, #35.)
            Log.terminal.notice("OAuth login URL detected, opening externally — len=\(loginURL.absoluteString.count, privacy: .public) hasRedirectURI=\(loginURL.absoluteString.contains("redirect_uri"), privacy: .public): \(loginURL.absoluteString)")
            NSWorkspace.shared.open(loginURL)
            sessionState.dismissNeedsAuth()
            // #42: clear re-auth for THIS pane's account (per-window), not the
            // global active — a 401 belongs to the account this pane spawned.
            config.account.map { accounts.clearForcedReauth($0.id) }
        case .needsReauth:
            // Live 401 → passive re-auth banner (#29) + force the active
            // account's needs-reauth so the switcher agrees with it (#31).
            Log.terminal.notice("hosted claude unauthenticated signal detected — surfacing re-auth banner (#29)")
            sessionState.markNeedsAuth()
            // #42: force re-auth on THIS pane's account (per-window-correct).
            config.account.map { accounts.forceReauth($0.id) }
        case .none:
            break
        }

        if let response = engine.processChunk(buffered, in: id) {
            terminal.send(response)
            // Reset buffer so we don't re-fire on the same text on
            // the next chunk.
            parser.reset()
        }
    }
}
