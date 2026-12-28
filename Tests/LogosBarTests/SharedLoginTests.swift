import AppKit
import Testing
@testable import LogosBar

/// Stands in for the menu bar and the keyboard of the user.
@MainActor
final class FakeEntrances {
    final class Icon: PanelIcon { var window: NSWindow? { nil } }

    private(set) weak var icon: Icon?
    private(set) weak var shortcut: NSObject?
    private(set) var openings: [@MainActor () -> Void] = []
    var isShortcutTaken = false

    var entrances: PanelEntrances {
        PanelEntrances(
            icon: { [self] action in
                let made = Icon()
                icon = made
                openings.append(action)
                return made
            },
            shortcut: { [self] action in
                guard !isShortcutTaken else { return nil }
                let made = NSObject()
                shortcut = made
                openings.append(action)
                return made
            })
    }
}

@Suite @MainActor
struct SharedLoginTests {
    private func login(_ fake: FakeEntrances, icon: Bool = true, apps: FakeApps = FakeApps(),
                       cswap: ScriptedCswap = ScriptedCswap([])) -> SharedLogin {
        SharedLogin(model: SwitcherModel { cswap }, entrances: fake.entrances,
                    standalone: StandaloneSwitcher(apps: apps.apps), showsIcon: icon, sessions: { 0 })
    }

    // spectra-scenario: cswap-switcher / Hiding the icon / icon and shortcut
    @Test(arguments: [(true, false, true, true), (false, false, false, true),
                      (true, true, false, false), (false, true, false, false)])
    func iconAndShortcut(setting: Bool, standalone: Bool, icon: Bool, shortcut: Bool) {
        let fake = FakeEntrances()
        let apps = FakeApps()
        if standalone { apps.launch() }
        let login = login(fake, icon: setting, apps: apps)
        #expect((fake.icon != nil) == icon)
        #expect((fake.shortcut != nil) == shortcut)
        withExtendedLifetime(login) {}
    }

    @Test func theSettingTakesEffectAtOnce() {
        let fake = FakeEntrances()
        let login = login(fake)
        #expect(fake.icon != nil)
        login.showsIcon = false
        #expect(fake.icon == nil && fake.shortcut != nil)
        login.showsIcon = true
        #expect(fake.icon != nil)
    }

    /// What the system tells about an app.
    private func tell(_ center: NotificationCenter, _ name: Notification.Name,
                      _ app: NSRunningApplication = FakeRunningApplication()) {
        center.post(name: name, object: nil, userInfo: [NSWorkspace.applicationUserInfoKey: app])
    }

    // spectra-scenario: cswap-switcher / The standalone app starts and ends / one after the other
    @Test func makesWayForTheStandaloneAppAndTakesOver() {
        let fake = FakeEntrances()
        let apps = FakeApps()
        let center = NotificationCenter()
        let login = login(fake, apps: apps)
        login.standalone.watch(center)
        #expect(fake.icon != nil && fake.shortcut != nil)
        #expect(!login.controller.context.standaloneRuns)

        tell(center, NSWorkspace.willLaunchApplicationNotification, FakeRunningApplication("org.example.other"))
        #expect(fake.icon != nil && fake.shortcut != nil)

        // The shortcut has to be free before the app asks for it.
        tell(center, NSWorkspace.willLaunchApplicationNotification)
        #expect(fake.icon == nil && fake.shortcut == nil)
        apps.launch()
        tell(center, NSWorkspace.didLaunchApplicationNotification)
        #expect(fake.icon == nil && fake.shortcut == nil)
        #expect(login.controller.context.standaloneRuns && !login.controller.context.hasShortcut)

        apps.quitAll()
        tell(center, NSWorkspace.didTerminateApplicationNotification)
        #expect(fake.icon != nil && fake.shortcut != nil)
        #expect(!login.controller.context.standaloneRuns && login.controller.context.hasShortcut)
    }

    // spectra-scenario: cswap-switcher / The standalone app starts and ends / it does not start after all
    @Test func takesOverWhenTheStandaloneAppDoesNotStart() async {
        let fake = FakeEntrances()
        let apps = FakeApps()
        let center = NotificationCenter()
        let login = login(fake, apps: apps)
        login.standalone.watch(center)
        tell(center, NSWorkspace.willLaunchApplicationNotification)
        #expect(fake.icon == nil && fake.shortcut == nil)
        apps.time += .seconds(10)
        apps.isTimeToStartOver = true
        for _ in 0..<400 where fake.icon == nil { try? await Task.sleep(for: .milliseconds(5)) }
        #expect(fake.icon != nil && fake.shortcut != nil)
    }

    /// `SharedLoginInLogosTests` open Settings.
    @Test func settingsDoNotTakeTheShortcutBackWhileTheStandaloneAppStarts() {
        let fake = FakeEntrances()
        let apps = FakeApps()
        let center = NotificationCenter()
        let login = login(fake, apps: apps)
        login.standalone.watch(center)
        tell(center, NSWorkspace.willLaunchApplicationNotification)
        login.standalone.refresh()
        #expect(fake.icon == nil && fake.shortcut == nil)
        apps.time += .seconds(9)
        login.standalone.refresh()
        #expect(fake.icon == nil && fake.shortcut == nil)
        // It never started.
        apps.time += .seconds(2)
        login.standalone.refresh()
        #expect(fake.icon != nil && fake.shortcut != nil)
    }

    // spectra-scenario: cswap-switcher / The standalone app starts and ends / another copy ends while it starts
    @Test(arguments: ["/Applications/Logos Switch.app", "/Users/test/Applications/Logos Switch.app"])
    func anotherCopyThatEndsDoesNotGiveTheShortcutBack(place: String) {
        let fake = FakeEntrances()
        let apps = FakeApps()
        let center = NotificationCenter()
        let login = login(fake, apps: apps)
        login.standalone.watch(center)
        let other = FakeRunningApplication(at: URL(filePath: place), process: 2)
        tell(center, NSWorkspace.willLaunchApplicationNotification)
        tell(center, NSWorkspace.didTerminateApplicationNotification, other)
        #expect(fake.icon == nil && fake.shortcut == nil)
        tell(center, NSWorkspace.didTerminateApplicationNotification)
        #expect(fake.icon != nil && fake.shortcut != nil)
    }

    // spectra-scenario: cswap-switcher / The standalone app starts and ends / Logos starts while it does
    @Test func makesWayAsSoonAsAnAppThatStartedEarlierIsListed() {
        let fake = FakeEntrances()
        let apps = FakeApps()
        let center = NotificationCenter()
        // Nobody listens yet.
        let app = FakeApps.App(at: FakeApps.home, quits: true)
        tell(center, NSWorkspace.willLaunchApplicationNotification)
        let login = login(fake, apps: apps)
        login.standalone.watch(center)
        #expect(fake.icon != nil && fake.shortcut != nil)
        apps.list(app)
        tell(center, NSWorkspace.didLaunchApplicationNotification)
        #expect(fake.icon == nil && fake.shortcut == nil)
    }

    @Test func aTakenShortcutIsTriedAgainAfterTheStandaloneApp() {
        let fake = FakeEntrances()
        fake.isShortcutTaken = true
        let apps = FakeApps()
        let login = login(fake, apps: apps)
        #expect(fake.icon != nil && !login.controller.context.hasShortcut)
        apps.launch()
        login.standalone.refresh()
        fake.isShortcutTaken = false
        apps.quitAll()
        login.standalone.refresh()
        #expect(login.controller.context.hasShortcut)
    }

    // spectra-scenario: cswap-switcher / Unavailable shortcut / the other app ends
    @Test func theShortcutIsTakenWhenTheAppThatHadItEnds() {
        let fake = FakeEntrances()
        fake.isShortcutTaken = true
        let center = NotificationCenter()
        let login = login(fake)
        login.standalone.watch(center)
        let other = FakeRunningApplication("org.example.other")
        tell(center, NSWorkspace.didTerminateApplicationNotification, other)
        #expect(!login.controller.context.hasShortcut)
        fake.isShortcutTaken = false
        tell(center, NSWorkspace.didTerminateApplicationNotification, other)
        #expect(login.controller.context.hasShortcut && fake.icon != nil)
    }

    // spectra-scenario: cswap-switcher / Quitting during an operation / what holds quitting back
    @Test func onlyAChangeOfTheLoginHoldsQuittingBack() async throws {
        NSApplication.shared.setActivationPolicy(.prohibited)
        let gate = CswapGate()
        let cswap = ScriptedCswap([.list(), .list(gate: gate), .success, .list(7)])
        let login = login(FakeEntrances(), cswap: cswap)
        let (model, panel) = (login.controller.model, login.controller.panel)
        panel.alphaValue = 0
        panel.ignoresMouseEvents = true
        defer { panel.orderOut(nil) }
        #expect(login.letsLogosQuit())
        await model.refresh()
        #expect(login.letsLogosQuit() && !panel.isVisible)

        let target = try #require(model.rows.last?.id)
        let change = Task { await model.switchLogin(to: target) }
        await gate.waitForArrival()
        #expect(login.operation == .switching)
        #expect(!login.letsLogosQuit() && panel.isVisible)
        await gate.resume()
        await change.value
        #expect(login.letsLogosQuit())
    }

    @Test(arguments: [CswapTool.version, .purge])
    func aCommandHoldsQuittingBackFromTheAgreementToItsEnd(tool: CswapTool) async {
        let (question, command, reading) = (CswapGate(), CswapGate(), CswapGate())
        let login = login(FakeEntrances(), cswap: ScriptedCswap([.list(gate: reading)]))
        let workspace = login.controller.workspace
        workspace.select(tool)
        let run = Task {
            await workspace.run(confirm: { _ in await question.pause(); return true }) { _ in
                await command.pause()
                return 0
            }
        }
        if tool == .purge {
            await question.waitForArrival()
            #expect(workspace.busy && login.operation == nil && login.letsLogosQuit())
            await question.resume()
        }
        await command.waitForArrival()
        // `SharedLoginInLogosTests` and `PanelSmokeTests` ask to quit now, which opens a window.
        #expect(login.operation == .command)
        await command.resume()
        await reading.waitForArrival()
        #expect(workspace.busy && login.operation == nil && login.letsLogosQuit())
        await reading.resume()
        await run.value
        #expect(login.letsLogosQuit())
    }

    @Test func aPanelOpenedWhileTheAccountsAreReadAfterACommandWaitsForThem() async {
        let (question, reading) = (CswapGate(), CswapGate())
        let cswap = ScriptedCswap([.list(gate: reading)])
        let login = login(FakeEntrances(), cswap: cswap)
        let (model, workspace) = (login.controller.model, login.controller.workspace)
        workspace.select(.purge)
        let run = Task {
            await workspace.run(confirm: { _ in await question.pause(); return true }) { _ in 0 }
        }
        await question.waitForArrival()
        await model.refresh()
        await question.resume()
        await reading.waitForArrival()
        await model.refresh()
        await reading.resume()
        await run.value
        // What the end of the command would start comes before this.
        await Task { @MainActor in }.value
        #expect(!model.refreshing && model.rows.count == 2)
        #expect(await cswap.commands == [.list])
    }

    @Test func refusingACommandLetsLogosQuit() async {
        let login = login(FakeEntrances())
        let workspace = login.controller.workspace
        workspace.select(.purge)
        await workspace.run(confirm: { _ in false }) { _ in Issue.record("ran"); return 0 }
        #expect(login.letsLogosQuit() && !workspace.busy)
    }
}

final class FakeRunningApplication: NSRunningApplication, @unchecked Sendable {
    private let identifier: String
    private let place: URL?
    private let process: pid_t
    init(_ identifier: String = "app.getlogos.logos.switch",
         at place: URL? = URL(filePath: "/Users/test/Applications/Logos Switch.app"), process: pid_t = 1) {
        self.identifier = identifier
        self.place = place
        self.process = process
    }
    override var bundleIdentifier: String? { identifier }
    override var bundleURL: URL? { place }
    override var processIdentifier: pid_t { process }
}
