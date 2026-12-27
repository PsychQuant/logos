import Foundation
import LogoSwitch
import LogosAccounts
import Testing
@testable import Logos

/// The process of a pane, up to the call that starts it and from the first chunk it prints: the
/// passive 401 re-auth banner (PsychQuant/logos#29/#30) and the spawn gate (#78).
///
/// The OAuth-authorize-URL test was removed: that detector path (#17) is a dead
/// end being retired by #34's `claude auth login` Sign-in button (#35), and a
/// claude authorize URL has no place in the test suite.
@Suite("PaneProcess", .serialized)
@MainActor
struct PaneProcessTests {

    private let terminal = FakeTerminal()
    private let state = TerminalSessionState()
    private let accounts = AccountManager(
        registry: AccountRegistry(indexFileURL: FileManager.default.temporaryDirectory
            .appendingPathComponent("pane-process-tests-\(UUID().uuidString)")
            .appendingPathComponent("index.json")),
        store: InMemoryActiveAccountStore(), ensureDirectory: { _ in })

    private func makeProcess(
        account: Account? = nil, rules: [AutoHandleRule] = [], isHosted: Bool = false,
        accounts: AccountManager? = nil
    ) -> PaneProcess {
        PaneProcess(
            config: ClaudeProcessConfig(executablePath: "/bin/echo", account: account),
            terminal: terminal, engine: AutoHandleEngine(rules: rules, persistence: nil),
            accounts: accounts ?? self.accounts, sessionState: state, isHostedUnitTesting: isHosted)
    }

    private func receive(_ text: String) { terminal.onChunk(Array(text.utf8)) }

    @Test("a single-chunk 401 flips needsAuth")
    func singleChunkFlipsNeedsAuth() {
        let process = makeProcess()
        #expect(process.start() == .started)
        #expect(state.needsAuth == false)
        receive("Please run /login · API Error: 401 Invalid authentication credentials\n")
        #expect(state.needsAuth == true)
    }

    @Test("a 401 split across chunks survives an interleaved auto-handle reset (#30 Item 1)")
    func splitSignalSurvivesReset() {
        // A rule firing on a sentinel forces `parser.reset()` between the two
        // halves of the 401 line — the precise condition that dropped the first
        // half before #30 routed the detectors through the reset-immune buffer.
        let process = makeProcess(rules: [
            AutoHandleRule(id: "r", name: "r", pattern: "RESETNOW", response: "x\n", cooldown: 0.001)
        ])
        #expect(process.start() == .started)

        receive("Please run /login\n")   // /login, no 401 yet
        #expect(state.needsAuth == false)
        receive("RESETNOW\n")            // rule fires → parser.reset()
        #expect(terminal.sent == Array("x\n".utf8))
        #expect(state.needsAuth == false)
        // The reset wiped the parser buffer, but the detector buffer retained the
        // "/login" half, so the co-occurrence is still seen → banner fires.
        receive("· API Error: 401\n")
        #expect(state.needsAuth == true)
    }

    @Test("a live 401 forces the needsReauth of the pane's account so the switcher agrees (#31)")
    func liveUnauthForcesSwitcherCoherence() throws {
        // #42: the account of the pane, not the active one.
        try accounts.createAccount(label: "active")
        let account = try accounts.createAccount(label: "work")
        let process = makeProcess(account: account)
        #expect(process.start() == .started)
        #expect(accounts.needsReauth(account) == false)   // authenticated baseline
        receive("Please run /login · API Error: 401 Invalid authentication credentials\n")
        #expect(state.needsAuth == true)
        #expect(accounts.needsReauth(account) == true)    // forced → switcher agrees with the banner
        #expect(accounts.accounts.filter(accounts.needsReauth).count == 1)
    }

    @Test("nothing starts in a process that runs unit tests (#84)")
    func hostedGateBlocksSpawn() {
        #expect(makeProcess(isHosted: true).start() == .heldBack)
        #expect(terminal.started == nil)
    }

    @Test("without the folder of the account nothing starts, and the banner shows")
    func noAccountFolder() throws {
        struct Failure: Error {}
        var fails = false
        let accounts = AccountManager(
            registry: AccountRegistry(indexFileURL: FileManager.default.temporaryDirectory
                .appendingPathComponent("pane-process-tests-\(UUID().uuidString)/index.json")),
            store: InMemoryActiveAccountStore(),
            ensureDirectory: { _ in if fails { throw Failure() } })
        let account = try accounts.createAccount(label: "work")
        fails = true
        #expect(makeProcess(account: account, accounts: accounts).start() == .noAccountFolder)
        #expect(terminal.started == nil)
        #expect(state.needsAuth)
    }
}
