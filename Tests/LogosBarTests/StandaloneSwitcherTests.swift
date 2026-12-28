import AppKit
import Testing
@testable import LogosBar

/// Stands in for the other apps on this Mac.
@MainActor
final class FakeApps {
    final class App: StandaloneApp {
        let bundleURL: URL?
        var isTerminated = false
        let quits: Bool
        private(set) var requests = 0
        init(at url: URL, quits: Bool) { bundleURL = url; self.quits = quits }
        func terminate() -> Bool {
            requests += 1
            if quits { isTerminated = true }
            return true
        }
    }

    static let home = URL(filePath: "/Users/test/Applications/Logos Switch.app")
    var copies: [URL] = [home]
    private(set) var running: [App] = []
    private(set) var trashed: [URL] = []
    private(set) var waits = 0
    var cannotTrash = false
    var time = Date(timeIntervalSince1970: 0)
    var meanwhile: () -> Void = {}

    @discardableResult
    func launch(at url: URL = home, quits: Bool = true) -> App {
        let app = App(at: url, quits: quits)
        running.append(app)
        return app
    }
    func quitAll() { running.forEach { $0.isTerminated = true } }

    var apps: StandaloneApps {
        StandaloneApps(
            running: { [self] in running },
            copies: { [self] in copies },
            trash: { [self] urls in
                if cannotTrash { throw CocoaError(.fileWriteNoPermission) }
                trashed += urls
                copies.removeAll(where: urls.contains)
            },
            wait: { [self] in waits += 1; meanwhile() },
            now: { [self] in time })
    }
}

@Suite @MainActor
struct StandaloneSwitcherTests {

    // spectra-scenario: cswap-switcher / Removing the standalone app / what is offered
    @Test(arguments: [
        ("/Users/test/Applications/Logos Switch.app", true),
        ("/Applications/Logos Switch.app", true),
        ("/Applications/Old/Logos Switch.app", false),
        ("/work/logos/.build/Logos Switch.app", false),
        ("/Users/test/.Trash/Logos Switch.app", false),
        ("/Users/other/Applications/Logos Switch.app", false)
    ])
    func onlyCopiesInTheApplicationsFoldersAreOffered(path: String, isOffered: Bool) {
        let url = URL(filePath: path)
        #expect(StandaloneApps.removable([url], home: URL(filePath: "/Users/test")) == (isOffered ? [url] : []))
        #expect(StandaloneApps.removable([], home: URL(filePath: "/Users/test")).isEmpty)
    }

    @Test func removingAsksTheAppToQuitFirst() async {
        let apps = FakeApps()
        let app = apps.launch()
        let switcher = StandaloneSwitcher(apps: apps.apps)
        var changes = 0
        switcher.changed = { changes += 1 }
        #expect(switcher.isRunning && switcher.copies == [FakeApps.home])
        #expect(await switcher.moveToTrash([FakeApps.home]) == .moved)
        #expect(app.requests == 1)
        #expect(apps.trashed == [FakeApps.home])
        #expect(!switcher.isRunning && switcher.copies.isEmpty && changes == 1)
    }

    // spectra-scenario: cswap-switcher / The standalone app does not quit / a busy app
    @Test func aBusyAppStaysWhereItIs() async {
        let apps = FakeApps()
        let app = apps.launch(quits: false)
        let switcher = StandaloneSwitcher(apps: apps.apps)
        #expect(await switcher.moveToTrash([FakeApps.home]) == .busy)
        #expect(app.requests == 1)
        #expect(apps.waits > 10 && apps.waits <= 100)
        #expect(apps.trashed.isEmpty && switcher.isRunning && switcher.copies == [FakeApps.home])
    }

    // spectra-scenario: cswap-switcher / Something changes while the app quits / changes during the wait
    @Test func aCopyThatWasStartedAgainStaysWhereItIs() async {
        let apps = FakeApps()
        let first = apps.launch(quits: false)
        apps.meanwhile = {
            guard !first.isTerminated else { return }
            first.isTerminated = true
            apps.launch(quits: false)
        }
        let switcher = StandaloneSwitcher(apps: apps.apps)
        #expect(await switcher.moveToTrash([FakeApps.home]) == .busy)
        #expect(apps.trashed.isEmpty && switcher.isRunning)
    }

    // spectra-scenario: cswap-switcher / Something changes while the app quits / changes during the wait
    @Test func aCopyNobodyWasAskedAboutStaysWhereItIs() async {
        let other = URL(filePath: "/Applications/Logos Switch.app")
        let apps = FakeApps()
        let app = apps.launch(quits: false)
        let switcher = StandaloneSwitcher(apps: apps.apps)
        apps.meanwhile = {
            app.isTerminated = true
            apps.copies = [FakeApps.home, other]
            switcher.refresh()
        }
        #expect(await switcher.moveToTrash([FakeApps.home]) == .moved)
        #expect(apps.trashed == [FakeApps.home] && switcher.copies == [other])
    }

    // spectra-scenario: cswap-switcher / Something changes while the app quits / changes during the wait
    @Test func aCopyThatStartsAgainStaysWhereItIs() async {
        let other = URL(filePath: "/Applications/Logos Switch.app")
        let apps = FakeApps()
        apps.copies = [other, FakeApps.home]
        let app = apps.launch(quits: false)
        let switcher = StandaloneSwitcher(apps: apps.apps)
        let center = NotificationCenter()
        switcher.watch(center)
        apps.meanwhile = {
            guard !app.isTerminated else { return }
            app.isTerminated = true
            for name in [NSWorkspace.didTerminateApplicationNotification, NSWorkspace.willLaunchApplicationNotification] {
                center.post(name: name, object: nil,
                            userInfo: [NSWorkspace.applicationUserInfoKey: FakeRunningApplication()])
            }
        }
        #expect(await switcher.moveToTrash([other, FakeApps.home]) == .busy)
        #expect(apps.trashed.isEmpty)
    }

    // spectra-scenario: cswap-switcher / Something changes while the app quits / changes during the wait
    @Test func whatHasTakenThePlaceOfTheAppStaysThere() async {
        let apps = FakeApps()
        let app = apps.launch(quits: false)
        let switcher = StandaloneSwitcher(apps: apps.apps)
        apps.meanwhile = {
            app.isTerminated = true
            apps.copies = []
        }
        #expect(await switcher.moveToTrash([FakeApps.home]) == .moved)
        #expect(apps.trashed.isEmpty && switcher.copies.isEmpty)
    }

    @Test func anAppRunningFromAnotherPlaceIsLeftAlone() async {
        let apps = FakeApps()
        let build = apps.launch(at: URL(filePath: "/work/logos/.build/Logos Switch.app"))
        let switcher = StandaloneSwitcher(apps: apps.apps)
        #expect(await switcher.moveToTrash([FakeApps.home]) == .moved)
        #expect(build.requests == 0 && !build.isTerminated)
        #expect(switcher.isRunning && apps.trashed == [FakeApps.home])
    }

    @Test func aCopyThatCannotBeMovedIsReported() async {
        let apps = FakeApps()
        apps.cannotTrash = true
        let switcher = StandaloneSwitcher(apps: apps.apps)
        #expect(await switcher.moveToTrash([FakeApps.home]) == .failed)
        #expect(switcher.copies == [FakeApps.home])
    }
}
