import Foundation

/// Where Logos keeps its settings when a test starts it, so that the test neither uses nor
/// changes those of the user.
enum SettingsDirectory {

    /// The folder after `--settings-directory`.
    static func requested(by arguments: [String]) -> String? {
        path(after: "--settings-directory", in: arguments)
    }

    /// The `cswap` a test wants (#166). Without it, a Logos that a test started has none, because
    /// the one of the user would change the login of every `claude` on this Mac. The management
    /// window runs nothing with another name.
    static func testCswap(for arguments: [String]) -> URL? {
        path(after: "--cswap", in: arguments).map { URL(filePath: $0) }
            .flatMap { $0.lastPathComponent == "cswap" ? $0 : nil }
    }

    /// Which `cswap` a start of Logos uses, and with it whether there is an icon and a shortcut.
    enum SharedLoginUse: Equatable { case ofTheUser, none, standIn(URL) }

    static func sharedLogin(for arguments: [String], isTest: Bool) -> SharedLoginUse {
        guard isTest else { return .ofTheUser }
        return testCswap(for: arguments).map(SharedLoginUse.standIn) ?? .none
    }

    private static func path(after name: String, in arguments: [String]) -> String? {
        guard let index = arguments.firstIndex(of: name),
              arguments.indices.contains(index + 1), arguments[index + 1].hasPrefix("/")
        else { return nil }
        return arguments[index + 1]
    }

    /// #27: a UI test (`--ui-testing`) gets a new folder for each launch, so that a crash halfway
    /// cannot leave its settings to the user either. So does an app that hosts unit tests (#152).
    /// `nil` is the folder of the user.
    static let ofThisRun = directory(
        for: CommandLine.arguments, isHostingTests: HostedTestEnvironment.isHostedUnitTesting())

    static func directory(for arguments: [String], isHostingTests: Bool) -> String? {
        if let requested = requested(by: arguments) { return requested }
        guard arguments.contains("--ui-testing") || isHostingTests else { return nil }
        let directory = NSTemporaryDirectory()
            + "logos-uitesting-settings-\(ProcessInfo.processInfo.processIdentifier)"
        try? FileManager.default.removeItem(atPath: directory)  // clean slate each launch
        return directory
    }

    static func persistence(
        in directory: String?, standard: SettingsPersistence = SettingsPersistence()
    ) -> SettingsPersistence {
        directory.map { SettingsPersistence(directory: $0) } ?? standard
    }

    /// The last workspace is a user default and not a file, so a test gets defaults of its own.
    static func lastWorkspace() -> WorkspacePersistence {
        guard ofThisRun != nil else { return WorkspacePersistence() }
        let name = "app.getlogos.logos.testing"
        guard let defaults = UserDefaults(suiteName: name) else { return WorkspacePersistence() }
        defaults.removePersistentDomain(forName: name)
        return WorkspacePersistence(defaults: defaults)
    }
}
