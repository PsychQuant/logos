import AppKit
import Observation

@MainActor
protocol StandaloneApp: AnyObject {
    var bundleURL: URL? { get }
    var isTerminated: Bool { get }
    func terminate() -> Bool
}

extension NSRunningApplication: StandaloneApp {}

/// What this Mac knows about the standalone app. Tests replace it.
@MainActor
struct StandaloneApps {
    var running: () -> [any StandaloneApp]
    var copies: () -> [URL]
    var trash: ([URL]) async throws -> Void
    var wait: () async -> Void
    var now: () -> Date = Date.init

    static let ofThisMac = StandaloneApps(
        running: {
            NSRunningApplication.runningApplications(withBundleIdentifier: StandaloneSwitcher.bundleIdentifier)
        },
        copies: {
            removable(
                NSWorkspace.shared.urlsForApplications(withBundleIdentifier: StandaloneSwitcher.bundleIdentifier),
                home: FileManager.default.homeDirectoryForCurrentUser)
        },
        trash: { _ = try await NSWorkspace.shared.recycle($0) },
        wait: { try? await Task.sleep(for: .milliseconds(100)) })
    static let none = StandaloneApps(running: { [] }, copies: { [] }, trash: { _ in }, wait: {})

    /// The system also finds copies in builds, backups and the Trash. Those are not an installation.
    static func removable(_ copies: [URL], home: URL) -> [URL] {
        let folders = [home.appending(path: "Applications").path, "/Applications"]
        return copies.filter { folders.contains($0.standardizedFileURL.deletingLastPathComponent().path) }
    }
}

/// Logos Switch, the app this panel came from. It has the same icon and shortcut.
@MainActor
@Observable
public final class StandaloneSwitcher {
    public enum Removal: Sendable { case moved, busy, failed }

    nonisolated static let bundleIdentifier = "app.getlogos.logos.switch"

    public private(set) var isRunning = false
    /// Where it is installed.
    public private(set) var copies: [URL] = []

    @ObservationIgnored var changed: @MainActor () -> Void = {}
    @ObservationIgnored private let apps: StandaloneApps
    @ObservationIgnored private var observers: [any NSObjectProtocol] = []
    @ObservationIgnored private var center: NotificationCenter?
    /// A copy is not among the running apps while it starts. When nothing more is heard of it
    /// until this time, it has not started.
    @ObservationIgnored private var starting: [URL?: Date] = [:]

    init(apps: StandaloneApps) {
        self.apps = apps
        refresh()
    }

    /// Follows the standalone app from now on.
    func watch(_ center: NotificationCenter = NSWorkspace.shared.notificationCenter) {
        // Before it has started, so that the shortcut is free when it asks for it.
        let names = [NSWorkspace.willLaunchApplicationNotification, NSWorkspace.didLaunchApplicationNotification,
                     NSWorkspace.didTerminateApplicationNotification]
        self.center = center
        observers = names.map { name in
            center.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
                guard app?.bundleIdentifier == Self.bundleIdentifier else { return }
                let copy = app?.bundleURL?.standardizedFileURL
                let isStarting = name == NSWorkspace.willLaunchApplicationNotification
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.starting[copy] = isStarting ? self.apps.now() + 10 : nil
                    self.refresh()
                }
            }
        }
    }

    public func refresh() {
        let wasRunning = isRunning
        isRunning = !startingCopies.isEmpty || apps.running().contains { !$0.isTerminated }
        copies = apps.copies()
        if isRunning != wasRunning { changed() }
    }

    /// Asks it to quit and moves it to the Trash. It refuses to quit during a login, and then
    /// nothing is moved.
    /// - Parameter agreed: The copies that the user was asked about.
    public func moveToTrash(_ agreed: [URL]) async -> Removal {
        refresh()
        let agreed = agreed.filter(copies.contains)
        for app in running(from: agreed) { _ = app.terminate() }
        for _ in 0..<50 where !running(from: agreed).isEmpty { await apps.wait() }
        defer { refresh() }
        // Meanwhile it can have been started again, or something else can have taken its place.
        refresh()
        guard running(from: agreed).isEmpty, startingCopies.isDisjoint(with: agreed.map(\.standardizedFileURL))
        else { return .busy }
        let places = agreed.filter(copies.contains)
        guard !places.isEmpty else { return .moved }
        do {
            try await apps.trash(places)
        } catch {
            return .failed
        }
        return .moved
    }

    private var startingCopies: Set<URL?> {
        Set(starting.filter { apps.now() < $0.value }.keys)
    }

    private func running(from places: [URL]) -> [any StandaloneApp] {
        let places = Set(places.map(\.standardizedFileURL.path))
        return apps.running().filter { app in
            !app.isTerminated && app.bundleURL.map { places.contains($0.standardizedFileURL.path) } == true
        }
    }

    isolated deinit {
        observers.forEach { center?.removeObserver($0) }
    }
}
