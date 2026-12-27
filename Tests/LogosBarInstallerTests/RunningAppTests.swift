import Foundation
import Testing
@testable import LogosBarInstaller

@MainActor
private final class FakeApp: SwitchProcess {
    let bundleIdentifier: String?
    let bundleURL: URL?
    let processIdentifier: pid_t
    var isFinishedLaunching = true
    var isTerminated = false
    var refusesQuit = false
    var ignoresQuit = false
    var attempts = 0

    init(_ path: URL, id: String = "app.getlogos.logos.switch", pid: pid_t = 1) {
        bundleIdentifier = id
        bundleURL = path
        processIdentifier = pid
    }

    func terminate() -> Bool {
        attempts += 1
        guard !refusesQuit else { return false }
        if !ignoresQuit { isTerminated = true }
        return true
    }
}

@MainActor
@Suite struct RunningAppTests {
    private let target = URL(filePath: "/fixture/Applications/Logos Switch.app")

    @Test func onlyExplicitInstallArgumentsStartInstallation() {
        #expect(InstallerMode(arguments: []) == .install)
        #expect(InstallerMode(arguments: ["--verify-only"]) == .verifyOnly)
        #expect(InstallerMode(arguments: ["--verify-only","other"]) == .invalid)
        #expect(InstallerMode(arguments: ["--skip-verification"]) == .invalid)
    }

    @Test func newAppCanStartAndExactCopyCanQuit() async throws {
        let app = FakeApp(target)
        var opened = false
        let runtime = RunningApp(list: { opened && !app.isTerminated ? [app] : [] }, open: { url in
            #expect(url == target)
            opened = true
            return app
        }, wait: { _ in })
        #expect(try await !runtime.stop(at: target))
        try await runtime.launch(at: target)
        #expect(opened)
        #expect(try await runtime.stop(at: target))
        #expect(app.attempts == 1)
    }

    @Test func sameIdentityElsewhereIsNotTerminated() async {
        let other = FakeApp(URL(filePath: "/fixture/other/Logos Switch.app"))
        let oldLogos = FakeApp(target, id: "app.getlogos.logos")
        for running in [[other], [oldLogos], [other, FakeApp(target)]] {
            let runtime = RunningApp(list: { running }, open: { _ in throw InstallError.launch }, wait: { _ in })
            await #expect(throws: InstallError.differentLocation) { try await runtime.stop(at: target) }
            await #expect(throws: InstallError.differentLocation) { try await runtime.launch(at: target) }
            #expect(running.allSatisfy { $0.attempts == 0 })
        }
    }

    @Test(arguments: [true,false])
    func neverForcesQuit(refusing: Bool) async {
        let app = FakeApp(target)
        app.refusesQuit = refusing
        app.ignoresQuit = true
        let runtime = RunningApp(list: { [app] }, open: { _ in app }, wait: { _ in })
        await #expect(throws: InstallError.busy) { try await runtime.stop(at: target) }
        #expect(app.attempts == 1)
        #expect(!app.isTerminated)
    }

    @Test(arguments: ["exited", "unfinished", "wrongPid"])
    func launchRequiresStableExpectedProcess(_ condition: String) async {
        let app = FakeApp(target)
        var current: FakeApp?
        let runtime = RunningApp(list: { current.map { [$0] } ?? [] }, open: { _ in
            current = app
            return app
        }, wait: { _ in
            if condition == "unfinished" { app.isFinishedLaunching = false }
            if condition == "exited" { app.isTerminated = true }
            if condition == "wrongPid" { current = FakeApp(target, pid: 2) }
        })
        await #expect(throws: InstallError.launch) { try await runtime.launch(at: target) }
    }

    @Test func existingBuildDoesNotSpawnAgain() async throws {
        let app = FakeApp(target)
        let runtime = RunningApp(list: { [app] }, open: { _ in throw InstallError.launch }, wait: { _ in })
        try await runtime.launch(at: target)
        #expect(app.attempts == 0)
    }
}
