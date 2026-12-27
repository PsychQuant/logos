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
    var trash: (URL) async throws -> Void
    var wait: () async -> Void

    static let ofThisMac = StandaloneApps(
        running: {
            NSRunningApplication.runningApplications(withBundleIdentifier: StandaloneSwitcher.bundleIdentifier)
        },
        copies: {
            removable(
                NSWorkspace.shared.urlsForApplications(withBundleIdentifier: StandaloneSwitcher.bundleIdentifier),
                home: FileManager.default.homeDirectoryForCurrentUser)
        },
        trash: { _ = try await NSWorkspace.shared.recycle([$0]) },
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

    init(apps: StandaloneApps) {
        self.apps = apps
        refresh()
    }

    /// Follows the standalone app from now on.
    func watch(_ center: NotificationCenter = NSWorkspace.shared.notificationCenter) {
        // Before it has started, so that the shortcut is free when it asks for it.
        let names = [NSWorkspace.willLaunchApplicationNotification, NSWorkspace.didLaunchApplicationNotification,
                     NSWorkspace.didTerminateApplicationNotification]
        observers = names.map { name in
            center.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
                guard app?.bundleIdentifier == Self.bundleIdentifier else { return }
                let isStarting = name == NSWorkspace.willLaunchApplicationNotification
                MainActor.assumeIsolated { self?.refresh(isStarting: isStarting) }
            }
        }
    }

    public func refresh() { refresh(isStarting: false) }

    private func refresh(isStarting: Bool) {
        let wasRunning = isRunning
        isRunning = isStarting || apps.running().contains { !$0.isTerminated }
        copies = apps.copies()
        if isRunning != wasRunning { changed() }
    }

    /// Asks it to quit and moves it to the Trash. It refuses to quit during a login, and then
    /// nothing is moved.
    public func moveToTrash() async -> Removal {
        refresh()
        let places = Set(copies.map(\.standardizedFileURL.path))
        let own = apps.running().filter { app in
            app.bundleURL.map { places.contains($0.standardizedFileURL.path) } == true
        }
        for app in own where !app.isTerminated { _ = app.terminate() }
        for _ in 0..<50 where own.contains(where: { !$0.isTerminated }) { await apps.wait() }
        defer { refresh() }
        guard own.allSatisfy(\.isTerminated) else { return .busy }
        do {
            for copy in copies { try await apps.trash(copy) }
        } catch {
            return .failed
        }
        return .moved
    }

    isolated deinit {
        observers.forEach(NSWorkspace.shared.notificationCenter.removeObserver)
    }
}
