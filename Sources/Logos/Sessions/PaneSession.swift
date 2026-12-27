import Foundation
import LogoSwitch
import LogosGateway
import Observation
import os

/// Keeps the records of the panes and knows the other panes.
@MainActor
protocol PaneKeeper: AnyObject {
    /// Not while Logos quits, or while the account or the project is being removed.
    func mayStart(_ session: PaneSession) -> Bool
    /// While Logos starts, waits until it is clear what the window shows, which can be another
    /// project than the saved one. False when the pane is not in front then.
    func isInFrontAfterStartUp(_ session: PaneSession) async -> Bool
    /// Also when the pane is closed but its `claude` still ends.
    func record(of session: PaneSession) -> PaneRecord?
    func update(_ session: PaneSession, _ change: (inout PaneRecord) -> Void)
    func isOpen(_ conversation: String, besides session: PaneSession) -> Bool
    /// The `claude` that was in the pane before could not be ended.
    func hasPredecessor(_ session: PaneSession) -> Bool
    func conversationChanged()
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
        case notStarted
        case predecessorRuns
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

    private(set) var state = State.idle
    private(set) var terminal: (any PaneTerminal)?
    /// The window that shows the terminal, which can be in one place only.
    private(set) var window: UUID?
    /// A gateway was wanted but is not there, so requests are not paced.
    private(set) var isUnpaced = false
    /// The user went to a conversation inside `claude` that another pane is in.
    private(set) var sharesConversation = false
    /// Counts up when the terminal should get the focus although it is shown already.
    private(set) var focusRequests = 0

    /// The conversation the running `claude` is in.
    @ObservationIgnored private(set) var conversation: String? {
        didSet { if conversation != oldValue { keeper?.conversationChanged() } }
    }

    @ObservationIgnored private let services: PaneServices
    @ObservationIgnored private weak var keeper: (any PaneKeeper)?
    @ObservationIgnored private var predecessor: Task<Void, Never>?
    @ObservationIgnored private var process: PaneProcess? {
        didSet { if (oldValue == nil) != (process == nil) { keeper?.runningChanged(self) } }
    }
    @ObservationIgnored private var configDir: String?
    /// The pane had a conversation, and there is no sign of the new one yet. Until there is, the
    /// record keeps the one before, so that nothing is lost when `claude` or Logos ends.
    @ObservationIgnored private var isProvisional = false
    /// Of a new conversation of which there is no other sign yet.
    @ObservationIgnored private var pendingTitle: String?
    @ObservationIgnored private var notingUse: Task<Void, Never>?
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
        usage.onTranscript = { [weak self] in self?.markUsed() }
    }

    /// Until the process is gone, also when the pane was closed before.
    var isRunning: Bool { process != nil }

    /// Where `claude` is, when there is one.
    var program: String? { services.program() }

    /// Waits for what goes on in the background.
    func settled() async {
        await starting?.value
        await notingUse?.value
        await returningGateway?.value
    }

    // MARK: Showing

    /// Takes the terminal into this window, and starts `claude` the first time.
    func show(in window: UUID) {
        self.window = window
        // `claude` can have been found since, for example by an import.
        if state == .idle || (state == .stopped(.noProgram) && services.program() != nil) {
            start(.continuing)
        }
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

    /// Asked after everything that takes time, because anything can happen meanwhile.
    private func goesOn(_ attempt: Int) -> Bool {
        guard isCurrent(attempt) else { return false }
        guard keeper?.mayStart(self) == true else {
            conversation = nil
            returnGateway()
            state = .ended
            return false
        }
        return true
    }

    private func launch(_ start: Start, _ attempt: Int) async {
        if await keeper?.isInFrontAfterStartUp(self) == false {
            if isCurrent(attempt) { state = .idle }
            return
        }
        await predecessor?.value
        await notingUse?.value
        guard goesOn(attempt), let keeper, var record = keeper.record(of: self) else { return }
        // Both would write the reports of this pane.
        guard !keeper.hasPredecessor(self) else { return state = .stopped(.predecessorRuns) }
        guard services.program() != nil else { return state = .stopped(.noProgram) }
        guard let account = WindowAccountResolver.resolve(
            selected: accountID, accounts: services.accounts.accounts)
        else { return state = .stopped(.noAccount) }
        let hasFolder = await MainScene.directoryExistsOffMain(record.folder)
        guard goesOn(attempt) else { return }
        guard hasFolder else { return state = .stopped(.folderIsGone) }

        if start == .continuing, let next = record.next {
            let exists = await services.hasTranscript(account.usageConfigDir, next)
            guard goesOn(attempt) else { return }
            keeper.update(self) {
                if exists { $0.enter(next, isUsed: true, title: nil) } else { $0.next = nil }
            }
            guard let updated = keeper.record(of: self) else { return }
            record = updated
        }
        var continued: String?
        if start == .continuing, let saved = record.conversation {
            let exists = await services.hasTranscript(account.usageConfigDir, saved)
            guard goesOn(attempt) else { return }
            if keeper.isOpen(saved, besides: self) {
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
        guard goesOn(attempt) else { return }
        guard case .resolved(let gatewayURL) = gateway else {
            conversation = nil
            if case .blocked(let reason) = gateway { state = .stopped(.gateway(reason: reason)) }
            return
        }
        // The system-default account is excluded because it is SUPPOSED to have no gateway.
        isUnpaced = gatewayURL == nil && services.settings.gatewayEnabled && !account.isSystemDefault
        // It can be another one by now.
        guard let program = services.program() else {
            conversation = nil
            returnGateway()
            return state = .stopped(.noProgram)
        }
        let arguments = SessionLaunch(
            continuing: continued, newID: UUID().uuidString.lowercased(),
            saved: services.settings.claudeExtraArgs,
            // The one it has was never used, so there is nothing to continue.
            isAnew: start == .anew || record.conversation != nil)
        // The saved arguments can name a conversation too.
        if let chosen = arguments.conversation, keeper.isOpen(chosen, besides: self) {
            conversation = nil
            returnGateway()
            return state = .stopped(.conversationIsOpen)
        }
        // Without an id, there can still be a conversation that the saved arguments lead to.
        isProvisional = arguments.conversation != record.conversation
            && (record.conversation != nil || start == .anew)
        run(program, arguments, in: record.folder, for: account, gatewayURL)
    }

    private func run(
        _ program: String, _ launch: SessionLaunch, in folder: String, for account: Account,
        _ gatewayURL: URL?
    ) {
        do {
            try services.reports.prepare(id)
        } catch {
            // Without reports, Logos knows the conversation it starts but not a later one.
            Log.session.error("no folder for session reports: \(String(describing: error))")
        }
        let config = services.settings.processConfig(
            executablePath: program, account: account, arguments: launch.arguments,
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
        configDir = account.usageConfigDir
        usage.track(configDir: configDir)
        pendingTitle = nil
        if isProvisional {
            follow(launch.conversation)
            keeper?.update(self) { $0.next = launch.conversation }
        } else {
            enter(launch.conversation)
        }
        let watcher = services.makeWatcher(services.reports.conversationFile(of: id), 0.2) {
            [weak self] in self?.readReport()
        }
        watcher.start()
        reportWatcher?.stop()
        reportWatcher = watcher
        state = .running
        let outcome = process.start()
        guard outcome != .started else { return }
        leaveProcess()
        if isProvisional { keeper?.update(self) { $0.next = nil } }
        isProvisional = false
        switch outcome {
        case .started: break
        case .heldBack: state = .starting
        case .noAccountFolder: state = .stopped(.noAccountFolder)
        case .failed: state = .stopped(.notStarted)
        }
    }

    // MARK: While it runs

    /// Follows `claude` into another conversation. Called when a report arrives.
    func readReport() {
        guard process != nil else { return }
        if let reported = services.reports.conversation(of: id) {
            if isProvisional || reported != conversation { enter(reported) }
        }
        // The size of the context window is reported beside it.
        usage.refresh()
    }

    private func follow(_ conversation: String?) {
        self.conversation = conversation
        sharesConversation = conversation.map { keeper?.isOpen($0, besides: self) ?? false } ?? false
        usage.setSessionId(conversation)
    }

    private func enter(_ conversation: String?) {
        isProvisional = false
        follow(conversation)
        guard keeper?.record(of: self)?.conversation != conversation else {
            keeper?.update(self) { $0.next = nil }
            return
        }
        keeper?.update(self) { $0.enter(conversation, isUsed: false, title: pendingTitle) }
        pendingTitle = nil
    }

    /// The other pane can leave the conversation, or end.
    func checkSharing() {
        guard sharesConversation else { return }
        sharesConversation = conversation.map { keeper?.isOpen($0, besides: self) ?? false } ?? false
    }

    private func markUsed() {
        if isProvisional { enter(conversation) }
        guard keeper?.record(of: self)?.isUsed == false else { return }
        keeper?.update(self) { $0.isUsed = true }
    }

    /// A conversation is also used when `claude` never answered: what the user wrote is in it.
    /// - Parameter conversation: The one `claude` ended in.
    private func noteUse(of conversation: String?, title: String?, isProvisional: Bool) async {
        defer { if isProvisional { keeper?.update(self) { $0.next = nil } } }
        guard let configDir, let conversation, let record = keeper?.record(of: self),
              isProvisional || (record.conversation == conversation && !record.isUsed),
              await services.hasTranscript(configDir, conversation),
              keeper?.record(of: self)?.conversation == record.conversation
        else { return }
        keeper?.update(self) {
            $0.enter(conversation, isUsed: true, title: $0.conversation == conversation ? $0.title : title)
        }
    }

    /// Keeps the title of the terminal, without the sign that moves while `claude` works.
    private func handleTitle(_ title: String) {
        let signs = title.prefix { "✳✶✻✽✢·*".contains($0) || ("\u{2800}"..."\u{28FF}").contains($0) }
        let shown = title.dropFirst(signs.count).trimmingCharacters(in: .whitespaces)
        // Until the conversation is about something, `claude` gives its own name.
        guard !shown.isEmpty, shown != "Claude Code" else { return }
        // Something else can set a title before `claude` does, so it is no sign of a conversation.
        if isProvisional { return pendingTitle = shown }
        guard let record = keeper?.record(of: self), record.title != shown else { return }
        keeper?.update(self) { $0.title = shown }
    }

    private func handleExit(_ code: Int32?) {
        // The last report can be younger than the last look.
        readReport()
        Log.terminal.notice("claude process exited — code=\(code.map { String($0) } ?? "signal", privacy: .public)")
        sessionState.markExited(code)
        let last = conversation, wasProvisional = isProvisional
        isProvisional = false
        leaveProcess()
        if state == .closed { services.reports.remove(id) }
        notingUse = Task { await noteUse(of: last, title: pendingTitle, isProvisional: wasProvisional) }
        if state == .running { state = .ended }
    }

    private func leaveProcess() {
        reportWatcher?.stop()
        reportWatcher = nil
        sharesConversation = false
        usage.stopWatching()
        conversation = nil
        process = nil
        returnGateway()
    }

    // MARK: Ending

    /// Ends `claude` but keeps the pane. Look at `isRunning` for whether that worked.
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
        usage.track(configDir: nil)
        return Task {
            await stopProcess()
            await settled()
            if process == nil { services.reports.remove(id) }
        }
    }

    private func stopProcess() async {
        guard process != nil, let terminal else { return }
        terminal.askToStop()
        if await !hasEnded(within: services.grace()) {
            Log.terminal.notice("claude did not stop when asked, forcing it")
            terminal.forceStop()
            if await !hasEnded(within: services.forcedGrace()) {
                Log.terminal.error("claude could not be ended")
            }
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
