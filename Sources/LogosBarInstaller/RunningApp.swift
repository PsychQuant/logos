import AppKit

enum InstallerMode {
    case install, verifyOnly, invalid
    init(arguments: [String]) {
        switch arguments {
        case []: self = .install
        case ["--verify-only"]: self = .verifyOnly
        default: self = .invalid
        }
    }
}

@MainActor
protocol SwitchProcess: AnyObject {
    var bundleIdentifier: String? { get }
    var bundleURL: URL? { get }
    var processIdentifier: pid_t { get }
    var isFinishedLaunching: Bool { get }
    var isTerminated: Bool { get }
    func terminate() -> Bool
}

extension NSRunningApplication: SwitchProcess {}

@MainActor
struct RunningApp {
    let list: () -> [any SwitchProcess]
    let open: (URL) async throws -> any SwitchProcess
    let wait: (Duration) async throws -> Void

    static let live = RunningApp(
        list: {
            NSRunningApplication.runningApplications(withBundleIdentifier: AppVerifier.Role.switcher.identifier)
        },
        open: { url in
            let configuration = NSWorkspace.OpenConfiguration()
            configuration.activates = false
            configuration.addsToRecentItems = false
            return try await NSWorkspace.shared.openApplication(at: url, configuration: configuration)
        },
        wait: { try await Task.sleep(for: $0) }
    )

    private func existing(at url: URL) throws -> (any SwitchProcess)? {
        let running = list().filter { !$0.isTerminated }
        guard let app = running.first else { return nil }
        guard running.count == 1,
              app.bundleIdentifier == AppVerifier.Role.switcher.identifier,
              app.bundleURL?.standardizedFileURL.path == url.standardizedFileURL.path else {
            throw InstallError.differentLocation
        }
        return app
    }

    func stop(at url: URL) async throws -> Bool {
        guard let app = try existing(at: url) else { return false }
        guard app.terminate() else { throw InstallError.busy }
        for _ in 0..<60 {
            if app.isTerminated, try existing(at: url) == nil { return true }
            try await wait(.milliseconds(100))
        }
        throw InstallError.busy
    }

    func launch(at url: URL) async throws {
        if let running = try existing(at: url) {
            guard running.isFinishedLaunching else { throw InstallError.busy }
            return
        }
        let started = try await open(url)
        try await wait(.seconds(1))
        guard !started.isTerminated, started.isFinishedLaunching,
              let running = try existing(at: url), running.processIdentifier == started.processIdentifier else {
            throw InstallError.launch
        }
    }
}
