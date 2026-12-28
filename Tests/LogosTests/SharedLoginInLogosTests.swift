import AppKit
import Testing
@testable import Logos
@testable import LogosBar

/// Two accounts. A switch waits until the test lets it go on.
private actor WaitingCswap: CswapRunning {
    nonisolated let executableURL: URL? = URL(filePath: "/fixture/cswap")
    private var active = 1
    private var waiting: CheckedContinuation<Void, Never>?
    var isWaiting: Bool { waiting != nil }

    func goOn() {
        waiting?.resume()
        waiting = nil
    }

    func perform(_ command: CswapCommand, onPending: @escaping @Sendable () -> Void) async throws -> CswapOutput {
        let text: String
        if case .switchAccount(let number) = command {
            await withCheckedContinuation { waiting = $0 }
            active = number
            text = #"{"schemaVersion":1,"switched":true,"to":{"number":2,"email":"b@example.org"}}"#
        } else {
            let accounts = [(1, "a"), (2, "b")].map {
                #"{"number":\#($0),"email":"\#($1)@example.org","organizationUuid":"","active":\#($0 == active),"usageStatus":"ok"}"#
            }
            text = #"{"schemaVersion":1,"activeAccountNumber":\#(active),"accounts":[\#(accounts.joined(separator: ","))]}"#
        }
        return CswapOutput(data: Data(text.utf8), exitCode: 0)
    }
}

@Suite("Shared login in Logos", .serialized)
@MainActor
struct SharedLoginInLogosTests {

    @Test("Logos stays open with its sessions while the login changes", .timeLimit(.minutes(1)))
    func quittingDuringASwitch() async throws {
        NSApplication.shared.setActivationPolicy(.prohibited)
        let bench = SessionBench()
        let account = try bench.account("a")
        bench.store.openProject(at: try bench.folder("alpha"), in: account)
        await bench.show(account)

        let cswap = WaitingCswap()
        let login = SharedLogin(
            model: SwitcherModel { cswap }, entrances: .none,
            standalone: StandaloneSwitcher(apps: .none), showsIcon: true, sessions: { 0 })
        let panel = login.controller.panel
        panel.alphaValue = 0
        panel.ignoresMouseEvents = true
        defer { panel.orderOut(nil) }
        LogosAppDelegate.sessions = bench.store
        LogosAppDelegate.sharedLogin = login
        defer { LogosAppDelegate.sessions = nil; LogosAppDelegate.sharedLogin = nil }

        let model = login.controller.model
        await model.refresh()
        let target = try #require(model.rows.last?.id)
        let change = Task { await model.switchLogin(to: target) }
        while await !cswap.isWaiting { try await Task.sleep(for: .milliseconds(5)) }

        #expect(LogosAppDelegate().applicationShouldTerminate(.shared) == .terminateCancel)
        #expect(panel.isVisible)
        #expect(bench.terminals.map(\.requests) == [[]])
        #expect(bench.store.runningCount(of: account) == 1)

        await cswap.goOn()
        await change.value
        #expect(model.status == .confirmed)
        #expect(login.operation == nil)
    }

    // spectra-scenario: cswap-switcher / Trying the panel / what a start uses
    @Test("which cswap a start of Logos uses", arguments: [
        ([], .ofTheUser),
        (["--cswap", "/fixture/cswap"], .ofTheUser),
        (["--settings-directory", "/tmp/try"], .none),
        (["--settings-directory", "/tmp/try", "--cswap", "/fixture/cswap"],
         .standIn(URL(filePath: "/fixture/cswap"))),
        (["--settings-directory", "/tmp/try", "--cswap", "cswap"], .none),
        (["--settings-directory", "/tmp/try", "--cswap", "/fixture/other"], .none)
    ] as [([String], SettingsDirectory.SharedLoginUse)])
    func whatAStartUses(arguments: [String], use: SettingsDirectory.SharedLoginUse) {
        let isTest = SettingsDirectory.directory(for: arguments, isHostingTests: false) != nil
        #expect(SettingsDirectory.sharedLogin(for: arguments, isTest: isTest) == use)
    }

    @Test("a Logos that a test started never runs the cswap of the user", arguments: [
        ([], nil),
        (["--cswap", "/fixture/cswap"], "/fixture/cswap"),
        (["--cswap", "cswap"], nil),
        (["--cswap", "/fixture/other"], nil),
        (["--cswap"], nil)
    ] as [([String], String?)])
    func cswapOfATest(arguments: [String], path: String?) {
        #expect(SettingsDirectory.testCswap(for: ["Logos"] + arguments)?.path == path)
    }
}
