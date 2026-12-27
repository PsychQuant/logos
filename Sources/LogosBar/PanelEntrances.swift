import AppKit
import Observation

/// The menu bar and the keyboard belong to the whole Mac, so tests replace them. What these
/// return is in place for as long as it is kept.
@MainActor
struct PanelEntrances {
    var icon: (_ action: @escaping @MainActor () -> Void) -> (any PanelIcon)?
    /// `nil` when the shortcut belongs to another app.
    var shortcut: (_ action: @escaping @MainActor () -> Void) -> AnyObject?

    static let ofThisMac = PanelEntrances(
        icon: { StatusIcon(action: $0) }, shortcut: { SwitchHotKey(action: $0) })
    static let none = PanelEntrances(icon: { _ in nil }, shortcut: { _ in nil })
}

@MainActor
protocol PanelIcon: AnyObject {
    /// The panel opens below it.
    var window: NSWindow? { get }
}

@MainActor
final class StatusIcon: NSObject, PanelIcon {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let action: @MainActor () -> Void
    var window: NSWindow? { item.button?.window }

    init(action: @escaping @MainActor () -> Void) {
        self.action = action
        super.init()
        item.button?.image = NSImage(
            systemSymbolName: "arrow.triangle.2.circlepath", accessibilityDescription: "Logos 共用登入")
        item.button?.toolTip = "Logos 共用登入"
        item.button?.target = self
        item.button?.action = #selector(press)
    }

    @objc private func press() { action() }

    isolated deinit { NSStatusBar.system.removeStatusItem(item) }
}

/// What the panel says besides the accounts.
@MainActor
@Observable
final class PanelContext {
    var hasShortcut = false
    var standaloneRuns = false
    @ObservationIgnored let sessions: @MainActor () -> Int

    init(sessions: @escaping @MainActor () -> Int = { 0 }) { self.sessions = sessions }
}
