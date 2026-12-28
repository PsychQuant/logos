import Foundation
import Observation

/// The panel for the login that every `claude` without an account of its own shares, and what
/// Logos decides about it: when it has an icon, and whether Logos can quit. `cswap` does the rest.
@MainActor
@Observable
public final class SharedLogin {

    /// What has to end before Logos may.
    public enum Operation: Sendable { case switching, command }

    public let standalone: StandaloneSwitcher

    public var showsIcon: Bool {
        didSet { if showsIcon != oldValue { place() } }
    }

    @ObservationIgnored let controller: MenuBarController

    /// - Parameter sessions: How many sessions of Logos use the shared login.
    public convenience init(showsIcon: Bool, sessions: @escaping @MainActor () -> Int) {
        self.init(model: SwitcherModel(), entrances: .ofThisMac,
                  standalone: StandaloneSwitcher(apps: .ofThisMac), showsIcon: showsIcon, sessions: sessions)
        standalone.watch()
    }

    /// For a Logos that a test started. It never runs the `cswap` of the user, and without
    /// another one it stays out of the menu bar and away from the keyboard. It never looks for the
    /// standalone app, which it could remove.
    public static func forTest(
        cswap: URL?, showsIcon: Bool, sessions: @escaping @MainActor () -> Int
    ) -> SharedLogin {
        forTest(cswap: cswap, entrances: .ofThisMac, showsIcon: showsIcon, sessions: sessions)
    }

    static func forTest(
        cswap: URL?, entrances: PanelEntrances, showsIcon: Bool, sessions: @escaping @MainActor () -> Int
    ) -> SharedLogin {
        let executable = cswap ?? URL(filePath: "/nonexistent/cswap")
        return SharedLogin(
            model: SwitcherModel { CswapClient(executable: executable) },
            entrances: cswap == nil ? .none : entrances,
            standalone: StandaloneSwitcher(apps: .none), showsIcon: showsIcon, sessions: sessions)
    }

    init(model: SwitcherModel, entrances: PanelEntrances, standalone: StandaloneSwitcher,
         showsIcon: Bool, sessions: @escaping @MainActor () -> Int) {
        self.standalone = standalone
        self.showsIcon = showsIcon
        controller = MenuBarController(model: model, entrances: entrances, sessions: sessions)
        standalone.changed = { [weak self] in self?.place() }
        place()
    }

    public func openPanel() { controller.showPanel() }

    public var operation: Operation? {
        if controller.workspace.isCommitted { return .command }
        return controller.model.status.changesLogin ? .switching : nil
    }

    /// Whether Logos may quit now. If not, this shows what it waits for.
    public func letsLogosQuit() -> Bool {
        guard operation != nil else { return true }
        showOperation()
        return false
    }

    private func showOperation() {
        switch operation {
        case .command: controller.showRunningCommand()
        case .switching: controller.showPanel()
        case nil: break
        }
    }

    /// The standalone app has an icon and the same shortcut, so there is one of each at a time.
    private func place() {
        controller.context.standaloneRuns = standalone.isRunning
        controller.place(icon: showsIcon && !standalone.isRunning, shortcut: !standalone.isRunning)
    }
}
