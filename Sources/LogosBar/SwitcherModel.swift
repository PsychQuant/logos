import Foundation
import LogosUsage
import Observation

protocol CswapRunning: Sendable {
    var executableURL: URL? { get }
    func perform(_ command: CswapCommand, onPending: @escaping @Sendable () -> Void) async throws -> CswapOutput
}

extension CswapClient: CswapRunning {}

struct InteractiveLaunch: Sendable {
    let executable: URL
    let arguments: [String]
    let directory: URL
    let environment: [String: String]
}

enum ManagementResult: Equatable, Sendable {
    case completed, loginVerified, unconfirmed, exit(Int32?), cancelled
    case busy, identityChanged, invalidDestination, notFound, couldNotStart
    case noChange, blocked, limitsChanged
}

private enum SwitchReceipt {
    case changed, unchanged, rejected, unknown

    init(_ output: CswapOutput, target: CswapIdentity) {
        guard output.exitCode == 0 else { self = .rejected; return }
        guard let receipt = try? JSONSerialization.jsonObject(with: output.data) as? [String: Any],
              CswapSchema.integer(receipt["schemaVersion"]) == CswapSchema.version,
              receipt["error"] == nil || receipt["error"] is NSNull,
              let changed = CswapSchema.boolean(receipt["switched"]),
              let to = receipt["to"] as? [String: Any],
              CswapSchema.integer(to["number"]) == target.number,
              to["email"] as? String == target.email else {
            self = .unknown
            return
        }
        switch (changed, receipt["reason"] as? String == "already-active") {
        case (true, false): self = .changed
        case (false, true): self = .unchanged
        default: self = .unknown
        }
    }
}

private extension CswapRunning {
    func readLimits() async throws -> UsageLimits {
        let output = try await perform(.limitSettings, onPending: {})
        return try UsageLimits.decode(output.data, exitCode: output.exitCode)
    }

    // Parsing and the shared-clock quota projection run away from the UI actor.
    func snapshot() async throws -> [UsageComparison] {
        let result = try await perform(.list, onPending: {})
        let list = try CswapList.decode(result.data, exitCode: result.exitCode)
        let now = Date()
        return list.accounts.map { UsageComparison(account: $0, now: now) }
    }

    func recommendation(in rows: [UsageComparison]) async throws -> CswapPreview {
        let output = try await perform(.preview, onPending: {})
        return try CswapPreview.decode(output.data, exitCode: output.exitCode) { number, email in
            rows.contains { $0.id.number == number && $0.id.email == email }
        }
    }

    func requestSwitch(to target: CswapIdentity, onPending: @escaping @Sendable () -> Void) async -> SwitchReceipt {
        do {
            let output = try await perform(.switchAccount(target.number), onPending: onPending)
            return SwitchReceipt(output, target: target)
        } catch {
            return .unknown
        }
    }
}

/// The app, not a panel appearance, owns the active operation.
@MainActor
@Observable
final class SwitcherModel {
    enum Problem: Sendable {
        case notFound, timedOut, unsupportedVersion, invalidResponse, failed

        init(_ error: Error) {
            switch error {
            case CswapProcessError.notFound: self = .notFound
            case CswapProcessError.timedOut: self = .timedOut
            case CswapListError.unsupportedSchema: self = .unsupportedVersion
            case CswapListError.invalidList: self = .invalidResponse
            default: self = .failed
            }
        }
    }

    enum Status: Equatable, Sendable {
        case idle, checking, switching, pending, managing, alreadyActive, staleSelection, confirmed, failed, unconfirmed

        var isBusy: Bool { changesLogin || self == .managing }
        var changesLogin: Bool { self == .checking || self == .switching || self == .pending }
    }

    enum Suggestion: Equatable {
        case idle, loading, result(CswapPreview), unavailable
    }

    private(set) var status = Status.idle
    private(set) var suggestion = Suggestion.idle
    private(set) var problem: Problem?
    private(set) var limits: UsageLimits?
    private(set) var rows: [UsageComparison] = [] {
        didSet {
            if let focusedAccount, !rows.contains(where: { $0.id == focusedAccount && $0.hasAction }) {
                self.focusedAccount = nil
            }
        }
    }

    enum Direction { case next, previous }
    var query = "" {
        didSet { focusedAccount = nil }
    }
    var order = UsageSortOrder.registry
    var focusedAccount: CswapIdentity?
    var visibleRows: [UsageComparison] {
        let matches = query.isEmpty ? rows : rows.filter { $0.account.matches(query) }
        return UsageComparison.ordered(matches, by: order)
    }

    func moveFocus(_ direction: Direction) {
        guard canAct else { return }
        let choices = visibleRows.filter(\.hasAction)
        guard let current = choices.firstIndex(where: { $0.id == focusedAccount }) else {
            focusedAccount = (direction == .next ? choices.first : choices.last)?.id
            return
        }
        let next = current + (direction == .next ? 1 : -1)
        if choices.indices.contains(next) { focusedAccount = choices[next].id }
    }

    private var refreshTask: Task<Void, Never>?
    @ObservationIgnored private var generation = 0
    /// The panel was opened during an operation, which may end without reading the accounts.
    @ObservationIgnored private var readingIsDue = false
    private let makeClient: @Sendable () async -> any CswapRunning

    var active: CswapAccount? { rows.first(where: \.account.active)?.account }
    var refreshing: Bool { refreshTask != nil }
    var canAct: Bool { !rows.isEmpty && !refreshing && !status.isBusy }

    init(makeClient: @escaping @Sendable () async -> any CswapRunning = { CswapClient() }) {
        self.makeClient = makeClient
    }

    func refresh() async {
        guard !status.isBusy else { readingIsDue = true; return }
        if let refreshTask {
            await refreshTask.value
            return
        }

        invalidateSuggestion()
        status = .idle
        let task = Task {
            _ = await load(using: makeClient())
            refreshTask = nil
        }
        refreshTask = task
        await task.value
    }

    func preview() async {
        guard canAct, suggestion != .loading else { return }
        let token = generation
        let snapshot = rows
        suggestion = .loading
        let result = try? await makeClient().recommendation(in: snapshot)
        guard token == generation else { return }
        suggestion = result.map(Suggestion.result) ?? .unavailable
    }

    func switchLogin(to target: CswapIdentity) async {
        guard canAct, rows.contains(where: { $0.id == target }) else { return }
        invalidateSuggestion()
        status = .checking
        let client = await makeClient()
        guard await load(using: client) else {
            status = .idle
            return
        }
        guard let row = rows.first(where: { $0.id == target }), row.display != .reloginRequired else {
            status = .staleSelection
            return
        }
        guard !row.account.active else {
            status = .alreadyActive
            return
        }

        let previous = active?.id
        let token = generation
        status = .switching
        let receipt = await client.requestSwitch(to: target) { [weak self] in
            Task { @MainActor in
                guard let self, self.generation == token, self.status == .switching else { return }
                self.status = .pending
            }
        }
        // A write can succeed even when the caller loses its response. Always read
        // the current identity again. Never replay the write or switch back.
        guard await load(using: client) else {
            status = .unconfirmed
            return
        }
        switch receipt {
        case .changed where active?.id == target: status = .confirmed
        case .unchanged where active?.id == target: status = .alreadyActive
        case .rejected where active?.id == previous: status = .failed
        default: status = .unconfirmed
        }
    }

    /// Read settings only on demand. An older read cannot replace a newer
    /// confirmed edit, or clear the account list if the CLI is incompatible.
    func refreshLimits() async {
        guard !status.isBusy else { return }
        let token = generation
        let loaded = try? await makeClient().readLimits()
        guard !Task.isCancelled, generation == token, !status.isBusy else { return }
        limits = loaded
    }

    func manage(_ request: ToolRequest, expecting identities: [CswapIdentity],
                expectedThreshold: UsageLimits.AccountThreshold? = nil,
                confirm: (String) async -> Bool,
                execute: (InteractiveLaunch) async throws -> Int32?) async -> ManagementResult {
        guard !status.isBusy, !refreshing else { return .busy }
        status = .managing
        defer {
            status = .idle
            if readingIsDue { Task { await refresh() } }
        }
        if let prompt = request.confirmation, !(await confirm(prompt)) { return .cancelled }
        invalidateSuggestion()
        let client = await makeClient()
        guard let executable = client.executableURL else { return .notFound }

        if request.limitChange != nil, let previous = limits {
            limits = try? await client.readLimits()
            guard limits == previous else { return .limitsChanged }
        }
        let previousRows = rows
        // Retain the identities that were visible when the user chose the action.
        // An empty destination becoming occupied is also a change of identity.
        let slots = request.requiredSlots + request.destinationSlots
        if !slots.isEmpty {
            guard await load(using: client) else { return .unconfirmed }
            for number in slots {
                let before = identities.first { $0.number == number }
                let after = rows.first { $0.id.number == number }?.id
                guard before == after, before != nil || !request.requiredSlots.contains(number) else {
                    return .identityChanged
                }
                if case .account = request.limitChange {
                    let oldValue = expectedThreshold ?? previousRows.first { $0.id == before }?.account.threshold
                    let newValue = rows.first { $0.id == after }?.account.threshold
                    guard let oldValue, oldValue != .invalid, oldValue == newValue else { return .limitsChanged }
                }
            }
            if request.tool == .move, let to = request.destinationSlots.first,
               to > max(99, rows.map(\.id.number).max() ?? 0) { return .invalidDestination }
        }
        guard !Task.isCancelled else { return .cancelled }
        var environment = CswapClient.environment
        environment["TERM"] = "xterm-256color"
        let command = InteractiveLaunch(executable: executable, arguments: request.arguments,
                                        directory: request.directory ?? FileManager.default.homeDirectoryForCurrentUser,
                                        environment: environment)
        let code: Int32?
        do { code = try await execute(command) }
        catch is CancellationError { return .cancelled }
        catch { return .couldNotStart }
        let refreshed = await load(using: client)
        if request.tool == .config, request.limitChange != nil {
            limits = try? await client.readLimits()
        }
        if request.tool == .auto, code == 2 { return .noChange }
        if request.tool == .auto, code == 3 { return .blocked }
        guard code == 0 else { return .exit(code) }
        guard refreshed else { return .unconfirmed }
        if let change = request.limitChange {
            switch change {
            case .account(let number, let value):
                let expected = value.map(UsageLimits.AccountThreshold.custom) ?? .inherited
                guard let id = identities.first(where: { $0.number == number }),
                      rows.first(where: { $0.id == id })?.account.threshold == expected else { return .unconfirmed }
            case .common, .weekly:
                guard limits?.confirms(change) == true else { return .unconfirmed }
            }
        }
        if request.tool == .relogin {
            guard let number = request.requiredSlots.first,
                  let expected = identities.first(where: { $0.number == number }),
                  let result = rows.first(where: { $0.id == expected }),
                  result.account.usageStatus == "ok" else { return .unconfirmed }
            return .loginVerified
        }
        return .completed
    }

    private func invalidateSuggestion() {
        generation += 1
        suggestion = .idle
    }

    private func load(using client: any CswapRunning) async -> Bool {
        // This reading also serves a panel that was opened while it ran.
        defer { readingIsDue = false }
        do {
            rows = try await client.snapshot()
            problem = nil
            return true
        } catch {
            rows = []
            problem = Problem(error)
            return false
        }
    }
}
