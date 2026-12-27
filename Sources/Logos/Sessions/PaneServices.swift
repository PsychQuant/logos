import Foundation
import LogoSwitch
import LogosGateway

/// What a pane needs to start its `claude`. The closures are the parts that tests replace.
@MainActor
struct PaneServices {
    let accounts: AccountManager
    let engine: AutoHandleEngine
    let settings: AdvancedSettings
    let gateways: GatewayPool
    let reports: ConversationReports
    /// The path of `claude`, if there is one.
    let program: () -> String?
    let baseEnvironment: () -> [String: String]
    let makeTerminal: () -> any PaneTerminal
    /// Whether a config dir has a transcript of this conversation.
    let hasTranscript: (_ configDir: String, _ conversation: String) async -> Bool
    let makeUsage: (_ pane: UUID, _ folder: String?) -> SessionUsageModel
    let makeWatcher: SessionUsageModel.MakeWatcher
    /// How long `claude` gets to stop by itself.
    let grace: () -> Duration
    /// How long it gets to disappear when it is forced to.
    let forcedGrace: () -> Duration
}

extension PaneServices {
    init(
        accounts: AccountManager, engine: AutoHandleEngine, settings: AdvancedSettings,
        terminalConfig: TerminalConfig, gateways: GatewayPool
    ) {
        let reports = ConversationReports.forThisRun()
        self.init(
            accounts: accounts, engine: engine, settings: settings, gateways: gateways,
            reports: reports,
            // H-Task 9: AdvancedSettings.claudePathOverride wins over PATH lookup. #24: a
            // `--ui-testing --claude-path` launch arg wins over everything.
            program: {
                TerminalConfig.uiTestingClaudePath()
                    ?? settings.claudePathOverride ?? terminalConfig.resolvedClaudePath
            },
            // #33: the user's REAL (login-shell) env, not the bare launchd env a Finder launch
            // provides.
            baseEnvironment: { LoginShellEnvironment.resolve() },
            makeTerminal: { SwiftTermPaneTerminal() },
            hasTranscript: { configDir, conversation in
                await Task.detached {
                    ClaudeUsageReader.sessionTranscriptURL(
                        inConfigDir: configDir, sessionId: conversation)
                        .map(ClaudeUsageReader.hasContent) ?? false
                }.value
            },
            makeUsage: {
                SessionUsageModel(
                    statusFile: reports.statusFile(of: $0),
                    conversationFile: reports.conversationFile(of: $0), folder: $1)
            },
            makeWatcher: { FileWatcher(path: $0, debounce: $1, maximumDelay: 2, callback: $2) },
            grace: { .seconds(5) }, forcedGrace: { .seconds(3) })
    }
}
