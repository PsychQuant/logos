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

    // spectra-scenario: cswap-switcher / The standalone app starts and ends / one after the other
    @Test func makesWayForTheStandaloneAppAndTakesOver() {
        let fake = FakeEntrances()
        let apps = FakeApps()
        let login = login(fake, apps: apps)
        #expect(fake.icon != nil && fake.shortcut != nil)
        #expect(!login.controller.context.standaloneRuns)

        apps.launch()
        login.standalone.refresh()
        #expect(fake.icon == nil && fake.shortcut == nil)
        #expect(login.controller.context.standaloneRuns && !login.controller.context.hasShortcut)

        apps.quitAll()
        login.standalone.refresh()
        #expect(fake.icon != nil && fake.shortcut != nil)
        #expect(!login.controller.context.standaloneRuns && login.controller.context.hasShortcut)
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

    // spectra-scenario: cswap-switcher / Quitting during an operation / what holds quitting back
    @Test func onlyAnOperationHoldsQuittingBack() async throws {
        let gate = CswapGate()
        let cswap = ScriptedCswap([.list(), .list(gate: gate), .success, .list(7)])
        let login = login(FakeEntrances(), cswap: cswap)
        let model = login.controller.model
        #expect(login.operation == nil)
        await model.refresh()
        #expect(login.operation == nil)

        let target = try #require(model.rows.last?.id)
        let change = Task { await model.switchLogin(to: target) }
        await gate.waitForArrival()
        #expect(login.operation == .switching)
        await gate.resume()
        await change.value
        #expect(login.operation == nil)
    }

    @Test func aCommandOfTheManagementWindowHoldsQuittingBack() async {
        let login = login(FakeEntrances(), cswap: ScriptedCswap([.list()]))
        let workspace = login.controller.workspace
        workspace.select(.version)
        let gate = CswapGate()
        let run = Task { await workspace.run(confirm: { _ in true }) { _ in await gate.pause(); return 0 } }
        await gate.waitForArrival()
        #expect(login.operation == .command)
        await gate.resume()
        await run.value
        #expect(login.operation == nil)
    }
}
