import AppKit
import Foundation
import LogoSwitch
import LogosAccounts
import LogosGateway
@testable import Logos

/// Stands in for a terminal, which cannot be made in `swift test`.
@MainActor
final class FakeTerminal: PaneTerminal {
    var onChunk: ([UInt8]) -> Void = { _ in }
    var onExit: (Int32?) -> Void = { _ in }
    var onTitle: (String) -> Void = { _ in }
    var onFocus: () -> Void = {}
    let view: NSView? = KeyView()

    /// Takes the keys, as a terminal does.
    private final class KeyView: NSView {
        override var acceptsFirstResponder: Bool { true }
    }

    private(set) var started: ClaudeProcessConfig?
    private(set) var sent: [UInt8] = []
    /// `stop` and `force`, in the order they were asked for.
    private(set) var requests: [String] = []

    /// Asking it to stop does nothing. `onExit` ends it.
    var isStubborn = false
    var fails = false

    func start(_ config: ClaudeProcessConfig) -> Bool {
        if !fails { started = config }
        return !fails
    }
    func send(_ bytes: [UInt8]) { sent += bytes }
    func focus() { view?.window?.makeFirstResponder(view) }
    func show(_ appearance: ResolvedTerminalAppearance) {}

    func askToStop() {
        requests.append("stop")
        if !isStubborn { onExit(0) }
    }

    func forceStop() {
        requests.append("force")
        if !isStubborn { onExit(nil) }
    }

    /// The value after this argument.
    func argument(_ name: String) -> String? {
        guard let arguments = started?.arguments, let index = arguments.firstIndex(of: name),
              arguments.indices.contains(index + 1)
        else { return nil }
        return arguments[index + 1]
    }
}

/// Everything a `SessionStore` needs, with a folder of its own and terminals that only record.
@MainActor
final class SessionBench {
    let directory = NSTemporaryDirectory() + "logos-bench-\(UUID().uuidString)"
    let accounts: AccountManager
    let projects: ProjectList
    let settings: AdvancedSettings
    let gateways: GatewayPool
    let gatewayLog = Steps()
    let workspaceDefaults: WorkspacePersistence
    private let tracker = IsolatedDefaultsTracker()
    private(set) var store: SessionStore!
    private let knobs = Knobs()

    /// What the store asks for. It lives as long as the store does, which can end something
    /// after the test is over.
    @MainActor
    private final class Knobs {
        var terminals: [FakeTerminal] = []
        var transcripts: Set<String> = []
        var makeTerminal: @MainActor () -> any PaneTerminal = { FakeTerminal() }
        var grace = Duration.seconds(5)
        var forcedGrace = Duration.seconds(3)
        var usageFolders: [String?] = []
        var program: String? = "/bin/claude"
    }

    /// Where `claude` is found, unless the settings say where it is.
    var program: String? {
        get { knobs.program }
        set { knobs.program = newValue }
    }

    /// Where the transcripts of the sessions are expected.
    var usageFolders: [String?] { knobs.usageFolders }

    /// In the order they were made, since the store was.
    var terminals: [FakeTerminal] { knobs.terminals }
    /// The conversations that have a transcript.
    var transcripts: Set<String> {
        get { knobs.transcripts }
        set { knobs.transcripts = newValue }
    }
    var makeTerminal: @MainActor () -> any PaneTerminal {
        get { knobs.makeTerminal }
        set { knobs.makeTerminal = newValue }
    }
    var grace: Duration {
        get { knobs.grace }
        set { knobs.grace = newValue }
    }

    var forcedGrace: Duration {
        get { knobs.forcedGrace }
        set { knobs.forcedGrace = newValue }
    }

    /// What happened, in order; also reachable from the pool, which is not on the main actor.
    final class Steps: @unchecked Sendable {
        private let lock = NSLock()
        private var list: [String] = []
        var all: [String] { lock.withLock { list } }
        func add(_ step: String) { lock.withLock { list.append(step) } }
    }

    init() {
        let persistence = SettingsPersistence(directory: directory + "/settings")
        accounts = AccountManager(
            registry: AccountRegistry(indexFileURL: URL(fileURLWithPath: directory + "/index.json")),
            store: InMemoryActiveAccountStore(), ensureDirectory: { _ in })
        projects = ProjectList(persistence: persistence)
        workspaceDefaults = WorkspacePersistence(defaults: tracker.make(prefix: "logos.test.bench"))
        settings = AdvancedSettings(persistence: persistence)
        settings.gatewayCommand = ["gateway"]
        let log = gatewayLog
        gateways = GatewayPool(
            linger: .zero, launch: { _ in log.add("start") }, terminate: { _ in log.add("stop") })
        restart()
    }

    deinit { tracker.teardown() }

    func remove() { try? FileManager.default.removeItem(atPath: directory) }

    /// A new store, which reads what the one before it saved.
    func restart() {
        knobs.terminals = []
        store = SessionStore(
            persistence: SettingsPersistence(directory: directory + "/settings"),
            projects: projects,
            lastWorkspace: workspaceDefaults,
            services: PaneServices(
                accounts: accounts,
                engine: AutoHandleEngine(rules: [], persistence: nil),
                settings: settings,
                gateways: gateways,
                reports: ConversationReports(directory: directory + "/reports"),
                program: { [settings, knobs] in settings.claudePathOverride ?? knobs.program },
                baseEnvironment: { ["PATH": "/bin"] },
                makeTerminal: { [knobs] in
                    let terminal = knobs.makeTerminal()
                    if let fake = terminal as? FakeTerminal { knobs.terminals.append(fake) }
                    return terminal
                },
                hasTranscript: { [knobs] _, id in knobs.transcripts.contains(id) },
                makeUsage: { [knobs] _, folder in
                    knobs.usageFolders.append(folder)
                    return SessionUsageModel(
                        read: { _, _ in nil }, makeWatcher: { _, _, _ in NoWatcher() })
                },
                makeWatcher: { _, _, _ in NoWatcher() },
                grace: { [knobs] in knobs.grace },
                forcedGrace: { [knobs] in knobs.forcedGrace }))
    }

    /// Leaves a report as the hook of `claude` does.
    func report(_ conversation: String, for pane: UUID) throws {
        let reports = ConversationReports(directory: directory + "/reports")
        try #"{"session_id":"\#(conversation)"}"#.write(
            toFile: reports.conversationFile(of: pane), atomically: true, encoding: .utf8)
    }

    private final class NoWatcher: UsageWatching {
        func start() {}
        func stop() {}
    }

    @discardableResult
    func account(_ label: String) throws -> String {
        try accounts.createAccount(label: label).id
    }

    func folder(_ name: String) throws -> String {
        let path = "\(directory)/work/\(name)"
        try FileManager.default.createDirectory(atPath: path, withIntermediateDirectories: true)
        return Project(path: path, name: "").path
    }

    /// Shows what a window of this account shows, and waits for what that starts.
    @discardableResult
    func show(_ account: String, in window: UUID = UUID()) async -> [PaneSession] {
        let panes = store.sessions(of: account).activeTab?.shownPaneIDs ?? []
        let sessions = panes.map { store.session(for: $0, of: account) }
        for session in sessions {
            session.show(in: window)
            await session.settled()
        }
        return sessions
    }

    func activePane(_ account: String) -> PaneRecord? { store.sessions(of: account).activePane }
}
