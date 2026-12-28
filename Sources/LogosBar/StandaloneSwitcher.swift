import AppKit
import Observation

@MainActor
protocol StandaloneApp: AnyObject {
    var bundleURL: URL? { get }
    var isTerminated: Bool { get }
    func terminate() -> Bool
}

extension NSRunningApplication: StandaloneApp {}

/// One installed app. An app that takes its place is another one.
public struct StandaloneCopy: Hashable, Sendable {
    public let url: URL
    let file: UInt64?

    init(url: URL, file: UInt64?) {
        self.url = url
        self.file = file
    }

    init(at url: URL) {
        let attributes = try? FileManager.default.attributesOfItem(atPath: url.path)
        self.init(url: url, file: (attributes?[.systemFileNumber] as? NSNumber)?.uint64Value)
    }
}

/// What this Mac knows about the standalone app. Tests replace it.
@MainActor
struct StandaloneApps {
    var running: () -> [any StandaloneApp]
    var copies: () -> [StandaloneCopy]
    var trash: ([URL]) async throws -> Void
    var wait: (Duration) async -> Void
    /// Not the date, which the user or a time server can set back.
    var now: () -> ContinuousClock.Instant = { .now }

    static let ofThisMac = StandaloneApps(
        running: {
            NSRunningApplication.runningApplications(withBundleIdentifier: StandaloneSwitcher.bundleIdentifier)
        },
        copies: {
            removable(
                NSWorkspace.shared.urlsForApplications(withBundleIdentifier: StandaloneSwitcher.bundleIdentifier),
                home: FileManager.default.homeDirectoryForCurrentUser).map(StandaloneCopy.init(at:))
        },
        trash: { _ = try await NSWorkspace.shared.recycle($0) },
        wait: { try? await Task.sleep(for: $0) })
    static let none = StandaloneApps(running: { [] }, copies: { [] }, trash: { _ in }, wait: { _ in })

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
    public private(set) var copies: [StandaloneCopy] = []

    @ObservationIgnored var changed: @MainActor () -> Void = {}
    @ObservationIgnored private let apps: StandaloneApps
    @ObservationIgnored private var observers: [any NSObjectProtocol] = []
    @ObservationIgnored private var center: NotificationCenter?
    private static let timeToStart = Duration.seconds(10)
    /// An app is not among the running ones while it starts. When nothing more is heard of it
    /// until this time, it has not started.
    @ObservationIgnored private var starting: [pid_t: (copy: URL?, until: ContinuousClock.Instant)] = [:]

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
                guard let app, app.bundleIdentifier == Self.bundleIdentifier else {
                    // It can have had the shortcut.
                    if name == NSWorkspace.didTerminateApplicationNotification {
                        MainActor.assumeIsolated { self?.changed() }
                    }
                    return
                }
                let (id, copy) = (app.processIdentifier, app.bundleURL?.standardizedFileURL)
                let isStarting = name == NSWorkspace.willLaunchApplicationNotification
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.starting[id] = isStarting ? (copy, self.apps.now() + Self.timeToStart) : nil
                    self.refresh()
                    if isStarting { self.refreshWhenItHasNotStarted() }
                }
            }
        }
    }

    private func refreshWhenItHasNotStarted() {
        let wait = apps.wait
        Task { [weak self] in
            await wait(Self.timeToStart)
            self?.refresh()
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
    public func moveToTrash(_ agreed: [StandaloneCopy]) async -> Removal {
        refresh()
        let agreed = agreed.filter(copies.contains)
        for app in running(from: agreed) { _ = app.terminate() }
        for _ in 0..<50 where !running(from: agreed).isEmpty { await apps.wait(.milliseconds(100)) }
        defer { refresh() }
        // Meanwhile it can have been started again, or something else can have taken its place.
        refresh()
        // macOS does not always say which copy starts.
        guard running(from: agreed).isEmpty,
              startingCopies.isDisjoint(with: [nil] + agreed.map(\.url.standardizedFileURL))
        else { return .busy }
        let places = agreed.filter(copies.contains)
        guard !places.isEmpty else { return .moved }
        do {
            try await apps.trash(places.map(\.url))
        } catch {
            return .failed
        }
        return .moved
    }

    private var startingCopies: Set<URL?> {
        Set(starting.values.filter { apps.now() < $0.until }.map(\.copy))
    }

    private func running(from copies: [StandaloneCopy]) -> [any StandaloneApp] {
        let places = Set(copies.map(\.url.standardizedFileURL.path))
        return apps.running().filter { app in
            !app.isTerminated && app.bundleURL.map { places.contains($0.standardizedFileURL.path) } == true
        }
    }

    isolated deinit {
        observers.forEach { center?.removeObserver($0) }
    }
}
