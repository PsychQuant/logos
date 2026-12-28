import AppKit
import SwiftUI
import Testing
@testable import Logos
@testable import LogosBar

/// Two accounts. A switch waits until the test lets it go on.
private actor WaitingCswap: CswapRunning {
    nonisolated let executableURL: URL? = URL(filePath: "/fixture/cswap")
    private var active = 1
    private var waiting: CheckedContinuation<Void, Never>?
    var isWaiting: Bool { waiting != nil }

    func pause() async {
        await withCheckedContinuation { waiting = $0 }
    }

    func goOn() {
        waiting?.resume()
        waiting = nil
    }

    func perform(_ command: CswapCommand, onPending: @escaping @Sendable () -> Void) async throws -> CswapOutput {
        let text: String
        if case .switchAccount(let number) = command {
            await pause()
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

    private enum Operation: CaseIterable { case theSwitch, aCommand }

    // spectra-scenario: cswap-switcher / Quitting during an operation / what holds quitting back
    @Test("Logos stays open with its sessions during an operation", .timeLimit(.minutes(1)),
          arguments: Operation.allCases)
    private func quitting(during operation: Operation) async throws {
        NSApplication.shared.setActivationPolicy(.prohibited)
        let bench = SessionBench()
        let account = try bench.account("a")
        bench.store.openProject(at: try bench.folder("alpha"), in: account)
        await bench.show(account)

        let cswap = WaitingCswap()
        let login = SharedLogin(
            model: SwitcherModel { cswap }, entrances: .none,
            standalone: StandaloneSwitcher(apps: .none), showsIcon: true, sessions: { 0 })
        let (panel, tools) = (login.controller.panel, login.controller.tools)
        for window in [panel, tools.window] {
            window.alphaValue = 0
            window.ignoresMouseEvents = true
        }
        defer { panel.orderOut(nil); tools.window.orderOut(nil) }
        LogosAppDelegate.sessions = bench.store
        LogosAppDelegate.sharedLogin = login
        defer { LogosAppDelegate.sessions = nil; LogosAppDelegate.sharedLogin = nil }

        let (model, workspace) = (login.controller.model, login.controller.workspace)
        await model.refresh()
        let target = try #require(model.rows.last?.id)
        workspace.select(.version)
        let run = Task {
            switch operation {
            case .theSwitch: await model.switchLogin(to: target)
            case .aCommand: await workspace.run(confirm: { _ in true }) { _ in await cswap.pause(); return 0 }
            }
        }
        while await !cswap.isWaiting { try await Task.sleep(for: .milliseconds(5)) }

        #expect(LogosAppDelegate().applicationShouldTerminate(.shared) == .terminateCancel)
        #expect(panel.isVisible == (operation == .theSwitch))
        #expect(tools.window.isVisible == (operation == .aCommand))
        #expect(bench.terminals.map(\.requests) == [[]])
        #expect(bench.store.runningCount(of: account) == 1)

        await cswap.goOn()
        await run.value
        #expect(login.operation == nil)
        if operation == .theSwitch { #expect(model.status == .confirmed) }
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
    ] as [([String], CswapUse)])
    func whatAStartUses(arguments: [String], use: CswapUse) {
        final class Icon: PanelIcon { var window: NSWindow? { nil } }
        let isTest = SettingsDirectory.directory(for: arguments, isHostingTests: false) != nil
        let used = SettingsDirectory.cswapUse(for: arguments, isTest: isTest)
        #expect(used == use)
        var icons = 0
        let login = SharedLogin(
            use: used, entrances: PanelEntrances(icon: { _ in icons += 1; return Icon() }, shortcut: { _ in NSObject() }),
            apps: .none, showsIcon: true, sessions: { 0 })
        #expect(icons == (use == .none ? 0 : 1))
        #expect(login.controller.context.hasShortcut == (use != .none))
        let executable: URL? = switch use {
        case .ofTheUser: CswapClient().executable
        case .none: nil
        case .standIn(let url): url
        }
        #expect(used.client.executable == executable)
    }

    @Test("the panel asks the stand-in, and never looks for the standalone app")
    func aStandInAnswers() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "logos-stand-in-\(UUID())")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let script = #"""
            #!/bin/sh
            printf '{"schemaVersion":1,"activeAccountNumber":null,"accounts":[{"number":4,"email":"demo@example.org","organizationUuid":"","active":false,"usageStatus":"ok"}]}'
            """#
        let cswap = folder.appending(path: "cswap")
        FileManager.default.createFile(
            atPath: cswap.path, contents: Data(script.utf8), attributes: [.posixPermissions: 0o755])
        let arguments = ["--settings-directory", folder.path, "--cswap", cswap.path]
        let apps = StandaloneApps(
            running: { Issue.record("looked for it"); return [] },
            copies: { Issue.record("looked for it"); return [] }, trash: { _ in }, wait: { _ in })
        let login = SharedLogin(
            use: SettingsDirectory.cswapUse(for: arguments, isTest: true), entrances: .none, apps: apps,
            showsIcon: true, sessions: { 0 })
        await login.controller.model.refresh()
        #expect(login.controller.model.rows.map(\.id.number) == [4])
    }

    // spectra-scenario: cswap-switcher / The standalone app starts and ends / Settings opened while it starts
    @Test("Settings do not take the shortcut back while the standalone app starts", .timeLimit(.minutes(1)))
    func settingsWhileTheStandaloneAppStarts() async throws {
        final class Starting: NSRunningApplication, @unchecked Sendable {
            override var bundleIdentifier: String? { "app.getlogos.logos.switch" }
            override var processIdentifier: pid_t { 1 }
        }
        final class Icon: PanelIcon { var window: NSWindow? { nil } }
        weak var icon: Icon?
        var (time, looks) = (Date(timeIntervalSince1970: 0), 0)
        let center = NotificationCenter()
        let standalone = StandaloneSwitcher(apps: StandaloneApps(
            running: { [] }, copies: { looks += 1; return [] }, trash: { _ in },
            wait: { _ in try? await Task.sleep(for: .seconds(60)) }, now: { time }))
        let login = SharedLogin(
            model: SwitcherModel { CswapUse.none.client },
            entrances: PanelEntrances(
                icon: { _ in let made = Icon(); icon = made; return made }, shortcut: { _ in NSObject() }),
            standalone: standalone, showsIcon: true, sessions: { 0 })
        standalone.watch(center)
        center.post(name: NSWorkspace.willLaunchApplicationNotification, object: nil,
                    userInfo: [NSWorkspace.applicationUserInfoKey: Starting()])
        #expect(!login.controller.context.hasShortcut && icon == nil)

        for (seconds, hasShortcut) in [(9.0, false), (2, true)] {
            time += seconds
            let before = looks
            let window = NSWindow(contentRect: NSRect(x: -20_000, y: -20_000, width: 500, height: 300),
                                  styleMask: [.titled], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = NSHostingView(rootView: Form { SharedLoginSection(login: login) }
                .environment(GeneralSettings(persistence: SettingsPersistence(
                    directory: NSTemporaryDirectory() + "logos-section-\(UUID())"))))
            window.orderFrontRegardless()
            defer { window.orderOut(nil) }
            while looks == before { try await Task.sleep(for: .milliseconds(5)) }
            #expect(login.controller.context.hasShortcut == hasShortcut && (icon != nil) == hasShortcut)
        }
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
