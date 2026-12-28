import AppKit
import Observation

/// The account picker retains what the user actually saw. A later list refresh
/// cannot silently retarget a selection to the new occupant of that number.
@MainActor @Observable
final class ToolWorkspace {
    enum LoginPhase {
        case checking, waiting, cancelling, retryCancellation, refreshing

        var canCancel: Bool { self == .checking || self == .waiting || self == .retryCancellation }
        var cancelTitle: String { self == .retryCancellation ? "再次取消登入" : "取消登入" }
    }

    let switcher: SwitcherModel
    private(set) var tool = CswapTool.login
    private(set) var accounts: [CswapAccount] = []
    private(set) var values: [String: String] = [:]
    private(set) var validation: String?
    private(set) var busy = false
    /// From the agreement of the user until the command has ended. Logos does not quit then.
    /// The question before it and the list that is read after it can be interrupted.
    private(set) var isCommitted = false
    /// Called when the command has ended, before the list is read again.
    @ObservationIgnored var commandEnded: @MainActor () -> Void = {}
    /// Another number for every form that the user is shown.
    @ObservationIgnored private(set) var form = 0
    /// The command has ended and the accounts are read again. A form that the user asks for
    /// meanwhile opens afterwards.
    @ObservationIgnored private var isReading = false
    @ObservationIgnored private var next: (tool: CswapTool, account: CswapIdentity?)?
    private(set) var result: ManagementResult?
    private(set) var terminal: CswapTerminal?
    private(set) var interruptRequested = false
    private(set) var loginPhase: LoginPhase?
    private(set) var limitTarget: UsageLimits.Target?
    private(set) var limitPage = 0
    private var initialLimitAccount: CswapIdentity?
    var query = ""

    init(switcher: SwitcherModel) {
        self.switcher = switcher
        accounts = switcher.rows.map(\.account)
    }

    var matches: [CswapTool] {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !term.isEmpty else { return CswapTool.allCases }
        // Search the verb only. Never apply pasted arguments to the form.
        let words = term.split(whereSeparator: \.isWhitespace)
        let isCommand = words.first?.lowercased() == "cswap" && words.count > 1
        let verb = isCommand ? words[1].lowercased() : term.lowercased()
        let aliases = ["ls": "list", "rm": "remove", "update": "upgrade", "--help": "help", "-h": "help"]
        let keyword = aliases[verb] ?? verb
        return CswapTool.allCases.filter { tool in
            var terms = [tool.title, tool.verb, tool.group]
            if tool == .threshold {
                terms += ["切換門檻", "共用上限", "每週上限", "五小時上限", "個別上限", "weekly", "limit",
                          "--threshold", "--weekly-threshold", UsageLimits.commonKey, UsageLimits.weeklyKey]
            }
            return terms.contains { $0.localizedCaseInsensitiveContains(keyword) }
                || tool.title.localizedCaseInsensitiveContains(term)
        }
    }

    var fields: [ToolField] { tool.fields(values) }

    /// Context menus only prepare the appropriate form. They never run it.
    func selectShortcut(_ tool: CswapTool, account: CswapIdentity?) {
        if isReading { next = (tool, account) }
        guard !busy, !switcher.status.isBusy, !switcher.refreshing else { return }
        query = ""
        select(tool, account: account)
        guard let account, validation == nil,
              let selected = accounts.first(where: { $0.id == account }) else { return }
        guard selected.shortcuts.contains(tool) else {
            values.removeAll()
            validation = "帳號狀態已變動，請重新選擇操作。"
            return
        }
        switch tool {
        case .priority, .alias, .map:
            values["mode"] = "set"
            if tool == .alias { values["value"] = selected.alias ?? "" }
        case .desktop: values["mode"] = "open"
        case .threshold:
            values.removeAll()
            initialLimitAccount = account
        default: break
        }
    }

    func select(_ tool: CswapTool, account: CswapIdentity? = nil) {
        guard !busy else { return }
        self.tool = tool
        if tool == .threshold { limitPage += 1 }
        values.removeAll()
        edit()
        if let account {
            guard accounts.contains(where: { $0.id == account }) else {
                validation = "帳號已變動，請重新選擇。"
                return
            }
            values["account"] = String(account.number)
        }
    }

    func set(_ key: String, to value: String) {
        guard !busy else { return }
        validation = nil
        if key == "mode" {
            let selected = values["account"]
            values.removeAll()
            if (tool == .priority || tool == .alias), value == "set" || value == "unset" {
                values["account"] = selected
            }
        }
        if key == "key" { values.removeValue(forKey: "value") }
        values[key] = value
    }

    func reset() {
        guard !busy else { return }
        query = ""
        select(.login)
    }

    func edit() {
        guard !busy else { return }
        form += 1
        initialLimitAccount = nil
        limitTarget = nil
        if tool == .threshold { values.removeAll() }
        if tool.isLogin && result == .cancelled { values.removeValue(forKey: "browser") }
        terminal = nil
        interruptRequested = false
        result = nil
        validation = nil
        let updated = switcher.rows.map(\.account)
        if accounts.map(\.id) != updated.map(\.id) {
            for key in ["account", "otherAccount", "slot"] { values.removeValue(forKey: key) }
        }
        accounts = updated
    }

    /// The first list can arrive while a form is open that has no accounts to pick from yet. A
    /// form that has shown some keeps those.
    func showFirstAccounts() {
        guard !busy, accounts.isEmpty else { return }
        accounts = switcher.rows.map(\.account)
    }

    func loadLimits(reloadAccounts: Bool = false) async {
        guard tool == .threshold, !busy else { return }
        let page = limitPage
        if reloadAccounts || switcher.rows.isEmpty || switcher.refreshing { await switcher.refresh() }
        guard !Task.isCancelled, page == limitPage, tool == .threshold else { return }
        await switcher.refreshLimits()
        guard !Task.isCancelled, page == limitPage, tool == .threshold, !busy else { return }
        if let account = initialLimitAccount, switcher.limits != nil {
            initialLimitAccount = nil
            beginLimitEdit(.account(account))
        }
    }

    func beginLimitEdit(_ target: UsageLimits.Target) {
        guard tool == .threshold, !busy, let limits = switcher.limits else { return }
        edit()
        let value: Double?
        switch target {
        case .common: value = limits.common
        case .weekly: value = limits.weekly
        case .account(let identity):
            guard let account = accounts.first(where: { $0.id == identity }), account.threshold != .invalid else {
                validation = "無法核對這個帳號的上限，請重新整理。"
                return
            }
            if case .custom(let pct) = account.threshold { value = pct } else { value = limits.common }
        }
        limitTarget = target
        values["value"] = value.map(UsageLimits.valueText) ?? ""
    }

    func request() throws -> ToolRequest {
        if tool == .threshold, let limitTarget {
            return try limitTarget.request(value: values["value"] ?? "", reset: values["reset"] == "1")
        }
        return try tool.request(values)
    }

    func runInTerminal(confirm: (String) async -> Bool) async {
        await run(confirm: confirm) { launch in
            let view = CswapTerminal(frame: NSRect(x: 0, y: 0, width: 760, height: 430))
            self.terminal = view
            return try await withCheckedThrowingContinuation { continuation in
                do {
                    try view.start(executable: launch.executable, arguments: launch.arguments,
                                   environment: launch.environment, directory: launch.directory) { code in
                        continuation.resume(returning: code)
                    }
                } catch {
                    self.terminal = nil
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    func interrupt() {
        if let loginPhase {
            guard loginPhase.canCancel else { return }
            if loginPhase != .checking {
                guard let terminal, terminal.isRunning else { return }
                terminal.interrupt()
                // Do not escalate or send another signal automatically. If the
                // same CLI is still waiting, let the user explicitly retry.
                Task { [weak self, weak terminal] in
                    try? await Task.sleep(for: .seconds(2))
                    guard let self, let terminal, self.terminal === terminal,
                          terminal.isRunning, self.loginPhase == .cancelling else { return }
                    self.loginPhase = .retryCancellation
                }
            }
            interruptRequested = true
            self.loginPhase = .cancelling
            return
        }
        guard busy, let terminal, terminal.isRunning else { return }
        interruptRequested = true
        terminal.interrupt()
    }

    func run(confirm: (String) async -> Bool, launch: (InteractiveLaunch) async throws -> Int32?) async {
        guard !busy, result == nil else { return }
        let action: ToolRequest
        do {
            action = try request()
        } catch {
            validation = (error as? ToolInputError)?.errorDescription ?? "請重新確認欄位。"
            return
        }
        validation = nil
        busy = true
        isCommitted = action.confirmation == nil
        if action.tool.isLogin { loginPhase = .checking }
        defer {
            loginPhase = nil
            busy = false
            isCommitted = false
            isReading = false
            if let next {
                self.next = nil
                selectShortcut(next.tool, account: next.account)
            }
        }
        let expectedThreshold = accounts.first { $0.id.number == action.requiredSlots.first }?.threshold
        let outcome = await switcher.manage(action, expecting: accounts.map(\.id),
                                            expectedThreshold: expectedThreshold, confirm: { question in
            self.isCommitted = await confirm(question)
            return self.isCommitted
        }) { command in
            defer {
                self.isCommitted = false
                self.isReading = true
                self.commandEnded()
            }
            // The user can cancel while the identity check is awaiting cswap.
            guard !self.interruptRequested else { throw CancellationError() }
            if action.tool.isLogin { self.loginPhase = .waiting }
            defer {
                if action.tool.isLogin {
                    self.terminal = nil
                    self.loginPhase = .refreshing
                }
            }
            return try await launch(command)
        }
        if outcome != .cancelled || interruptRequested {
            result = interruptRequested ? .cancelled : outcome
            if limitTarget != nil || [.addToken, .importAccounts, .export].contains(tool) {
                terminal = nil
            }
        }
    }
}
