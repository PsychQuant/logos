import Foundation
import LogoSwitch
import LogosGateway
import Observation
import os

/// Keeps the records of the panes and knows the other panes.
@MainActor
protocol PaneKeeper: AnyObject {
    var isQuitting: Bool { get }
    func record(of pane: UUID) -> PaneRecord?
    func update(_ pane: UUID, _ change: (inout PaneRecord) -> Void)
    func isOpen(_ conversation: String, besides pane: UUID) -> Bool
    func runningChanged(_ session: PaneSession)
    func focused(_ session: PaneSession)
}

/// What runs in a pane: the terminal, its `claude`, its share of the gateway and its usage (#152).
///
/// A window only shows it. It starts when it is shown first and then stays, shown or not, until
/// the pane is closed.
@Observable
@MainActor
final class PaneSession: Identifiable {

    enum State: Equatable {
        /// Not shown yet.
        case idle
        case starting
        case running
        case stopped(Problem)
        case ended
        case closed
    }

    /// Why `claude` could not start. None of these goes away by itself.
    enum Problem: Equatable {
        case noProgram
        case noAccount
        case noAccountFolder
        case folderIsGone
        case conversationIsGone
        case conversationIsOpen
        case gateway(reason: String)
    }

    enum Start {
        /// Continue if there is something to continue.
        case continuing
        case anew
    }

    let id: UUID
    let accountID: String
    let usage: SessionUsageModel
    let sessionState = TerminalSessionState()

    private(set) var state = State.idle {
        didSet { if (oldValue == .running) != isRunning { keeper?.runningChanged(self) } }
    }
    private(set) var terminal: (any PaneTerminal)?
    /// The window that shows the terminal, which can be in one place only.
    private(set) var window: UUID?
    /// A gateway was wanted but is not there, so requests are not paced.
    private(set) var isUnpaced = false
    /// Counts up when the terminal should get the focus although it is shown already.
    private(set) var focusRequests = 0

    /// The conversation the running `claude` is in.
    @ObservationIgnored private(set) var conversation: String?

    @ObservationIgnored private let services: PaneServices
    @ObservationIgnored private weak var keeper: (any PaneKeeper)?
    @ObservationIgnored private var predecessor: Task<Void, Never>?
    @ObservationIgnored private var process: PaneProcess?
    @ObservationIgnored private var reportWatcher: (any UsageWatching)?
    /// The present attempt to start. One that was overtaken must change nothing any more.
    @ObservationIgnored private var attempt = 0
    @ObservationIgnored private var starting: Task<Void, Never>?
    @ObservationIgnored private var holdsGateway = false
    @ObservationIgnored private var returningGateway: Task<Void, Never>?

    /// - Parameters:
    ///   - folder: Where `claude` works.
    ///   - predecessor: What still ends the session that was in this pane before.
    init(
        id: UUID, accountID: String, folder: String?, services: PaneServices,
        keeper: any PaneKeeper,
        predecessor: Task<Void, Never>? = nil
    ) {
        self.id = id
        self.accountID = accountID
        self.services = services
        self.keeper = keeper
        self.predecessor = predecessor
        usage = services.makeUsage(id, folder)
        usage.onAnswer = { [weak self] in self?.markUsed() }
    }

    var isRunning: Bool { state == .running }

    /// Waits for what goes on in the background.
    func settled() async {
        await starting?.value
        await returningGateway?.value
    }

    // MARK: Showing

    /// Takes the terminal into this window, and starts `claude` the first time.
    func show(in window: UUID) {
        self.window = window
        if state == .idle { start(.continuing) }
    }

    func hide(in window: UUID) {
        if self.window == window { self.window = nil }
    }

    func requestFocus() { focusRequests += 1 }

    // MARK: Starting

    /// Starts again after `claude` ended or could not start.
    func restart(_ start: Start) {
        guard state != .starting, state != .running, state != .closed else { return }
        if sessionState.hasExited { sessionState.restart() }
        self.start(start)
    }

    private func start(_ start: Start) {
        attempt += 1
        state = .starting
        starting = Task { [attempt] in await launch(start, attempt) }
    }

    private func isCurrent(_ attempt: Int) -> Bool {
        attempt == self.attempt && state == .starting
    }

    private func launch(_ start: Start, _ attempt: Int) async {
        await predecessor?.value
        guard isCurrent(attempt), let keeper, !keeper.isQuitting, let record = keeper.record(of: id)
        else { return }
        guard let program = services.program() else { return state = .stopped(.noProgram) }
        guard let account = WindowAccountResolver.resolve(
            selected: accountID, accounts: services.accounts.accounts)
        else { return state = .stopped(.noAccount) }
        let hasFolder = await MainScene.directoryExistsOffMain(record.folder)
        guard isCurrent(attempt) else { return }
        guard hasFolder else { return state = .stopped(.folderIsGone) }

        var continued: String?
        if start == .continuing, let saved = record.conversation {
            let exists = await services.hasTranscript(account.usageConfigDir, saved)
            guard isCurrent(attempt) else { return }
            if keeper.isOpen(saved, besides: id) {
                return state = .stopped(.conversationIsOpen)
            }
            if exists {
                continued = saved
            } else if record.isUsed {
                return state = .stopped(.conversationIsGone)
            }
        }
        // From here on, no other pane may continue it.
        conversation = continued

        let gateway = await acquireGateway(for: account, attempt)
        guard isCurrent(attempt) else { return }
        guard case .resolved(let gatewayURL) = gateway else {
            conversation = nil
            if case .blocked(let reason) = gateway { state = .stopped(.gateway(reason: reason)) }
            return
        }
        // The system-default account is excluded because it is SUPPOSED to have no gateway.
        isUnpaced = gatewayURL == nil && services.settings.gatewayEnabled && !account.isSystemDefault
        run(program, in: record.folder, for: account, gatewayURL, continuing: continued)
    }

    private func run(
        _ program: String, in folder: String, for account: Account, _ gatewayURL: URL?,
        continuing: String?
    ) {
        let launch = SessionLaunch(
            continuing: continuing, newID: UUID().uuidString.lowercased(),
            saved: services.settings.claudeExtraArgs)
        do {
            try services.reports.prepare(id)
        } catch {
            // Without reports, Logos knows the conversation it starts but not a later one.
            Log.session.error("no folder for session reports: \(String(describing: error))")
        }
        let config = services.settings.processConfig(
            executablePath: program, account: account, sessionArguments: launch.arguments,
            workingDirectory: folder,
            baseEnvironment: services.baseEnvironment()
                .merging(services.reports.environment(for: id)) { $1 },
            gatewayBaseURL: gatewayURL)

        let terminal = services.makeTerminal()
        terminal.onExit = { [weak self] in self?.handleExit($0) }
        terminal.onTitle = { [weak self] in self?.handleTitle($0) }
        terminal.onFocus = { [weak self] in
            if let self { keeper?.focused(self) }
        }
        let process = PaneProcess(
            config: config, terminal: terminal, engine: services.engine,
            accounts: services.accounts, sessionState: sessionState)
        self.terminal = terminal
        self.process = process

        // A process can end while it starts, so everything it leads to must be ready.
        usage.track(configDir: account.usageConfigDir)
        enter(launch.conversation)
        let watcher = services.makeWatcher(services.reports.conversationFile(of: id), 0.2) {
            [weak self] in self?.readReport()
        }
        watcher.start()
        reportWatcher?.stop()
        reportWatcher = watcher
        state = .running
        switch process.start() {
        case .started: break
        case .heldBack: state = .starting
        case .noAccountFolder:
            leaveProcess()
            state = .stopped(.noAccountFolder)
        }
    }

    // MARK: While it runs

    /// Follows `claude` into another conversation. Called when a report arrives.
    func readReport() {
        guard isRunning else { return }
        if let reported = services.reports.conversation(of: id), reported != conversation {
            enter(reported)
        }
        // The size of the context window is reported beside it.
        usage.refresh()
    }

    private func enter(_ conversation: String?) {
        self.conversation = conversation
        usage.setSessionId(conversation)
        guard keeper?.record(of: id)?.conversation != conversation else { return }
        keeper?.update(id) {
            $0.conversation = conversation
            $0.isUsed = false
            $0.title = nil
        }
    }

    private func markUsed() {
        guard keeper?.record(of: id)?.isUsed == false else { return }
        keeper?.update(id) { $0.isUsed = true }
    }

    /// Keeps the title of the terminal, without the sign that moves while `claude` works.
    private func handleTitle(_ title: String) {
        let signs = title.prefix { "✳✶✻✽✢·*".contains($0) || ("\u{2800}"..."\u{28FF}").contains($0) }
        let shown = title.dropFirst(signs.count).trimmingCharacters(in: .whitespaces)
        // Until the conversation is about something, `claude` gives its own name.
        guard !shown.isEmpty, shown != "Claude Code" else { return }
        guard let record = keeper?.record(of: id), record.title != shown else { return }
        keeper?.update(id) { $0.title = shown }
    }

    private func handleExit(_ code: Int32?) {
        // The last report can be younger than the last look.
        readReport()
        Log.terminal.notice("claude process exited — code=\(code.map { String($0) } ?? "signal", privacy: .public)")
        sessionState.markExited(code)
        leaveProcess()
        if state == .running { state = .ended }
    }

    private func leaveProcess() {
        process = nil
        conversation = nil
        returnGateway()
    }

    // MARK: Ending

    /// Ends `claude` but keeps the pane.
    func end() async {
        attempt += 1
        if state == .starting { state = .ended }
        await stopProcess()
        await settled()
    }

    /// Ends `claude` for good. The result is done when nothing of it is left.
    func close() -> Task<Void, Never> {
        attempt += 1
        state = .closed
        window = nil
        reportWatcher?.stop()
        usage.track(configDir: nil)
        return Task {
            await stopProcess()
            await settled()
            services.reports.remove(id)
        }
    }

    private func stopProcess() async {
        guard process != nil, let terminal else { return }
        terminal.askToStop()
        if await !hasEnded(within: services.grace()) {
            Log.terminal.notice("claude did not stop when asked, forcing it")
            terminal.forceStop()
            _ = await hasEnded(within: .seconds(1))
        }
    }

    private func hasEnded(within duration: Duration) async -> Bool {
        let deadline = ContinuousClock.now + duration
        while process != nil {
            if ContinuousClock.now >= deadline { return false }
            try? await Task.sleep(for: .milliseconds(20))
        }
        return true
    }

    // MARK: Gateway

    private func acquireGateway(for account: Account, _ attempt: Int) async -> GatewayResolution {
        guard services.settings.gatewayEnabled else { return .success(nil) }
        await returningGateway?.value
        do {
            let url = try await services.gateways.acquire(
                account: account,
                command: services.settings.gatewayCommand ?? GatewayCommandResolver.resolve(),
                upstream: account.upstream.flatMap(URL.init(string:)))
            // Without a URL there is no share to give back.
            holdsGateway = url != nil
            if !isCurrent(attempt) { returnGateway() }
            return .success(url)
        } catch {
            return GatewayResolution.classify(
                hasCustomUpstream: account.upstream != nil,
                error: .unavailable(error.localizedDescription))
        }
    }

    private func returnGateway() {
        guard holdsGateway else { return }
        holdsGateway = false
        returningGateway = Task { [services, accountID] in
            await services.gateways.release(accountID: accountID)
        }
    }
}
