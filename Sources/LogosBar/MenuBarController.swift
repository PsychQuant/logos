import AppKit
import Carbon.HIToolbox
import SwiftUI

@MainActor
final class MenuBarController: NSObject, NSWindowDelegate {
    let panel: SwitcherPanel
    let model: SwitcherModel
    let workspace: ToolWorkspace
    let context: PanelContext
    private let entrances: PanelEntrances
    private var icon: (any PanelIcon)?
    private var shortcut: AnyObject?
    private var management: ToolWindowController?
    var tools: ToolWindowController {
        if let management { return management }
        let controller = ToolWindowController(workspace: workspace)
        management = controller
        return controller
    }

    init(model: SwitcherModel, entrances: PanelEntrances = .none, sessions: @escaping @MainActor () -> Int = { 0 }) {
        self.model = model
        self.entrances = entrances
        context = PanelContext(sessions: sessions)
        workspace = ToolWorkspace(switcher: model)
        panel = SwitcherPanel(model: model)
        super.init()

        panel.delegate = self
        let view = SwitcherView(workspace: workspace, context: context, shortcut: { [weak self] tool, account in
            self?.showShortcut(tool, account: account)
        }) { [weak self] account in
            self?.showManagement(account)
        }
        panel.contentView = NSHostingView(rootView: view)
    }

    func place(icon wantsIcon: Bool, shortcut wantsShortcut: Bool) {
        if !wantsIcon {
            icon = nil
        } else if icon == nil {
            icon = entrances.icon { [weak self] in self?.toggle() }
        }
        if !wantsShortcut {
            shortcut = nil
        } else if shortcut == nil {
            shortcut = entrances.shortcut { [weak self] in self?.toggle() }
        }
        context.hasShortcut = shortcut != nil
    }

    func showManagement(_ account: CswapIdentity? = nil) {
        panel.orderOut(nil)
        tools.show(account)
    }

    func showShortcut(_ tool: CswapTool, account: CswapIdentity?) {
        guard !model.status.isBusy, !model.refreshing, !workspace.busy else { return }
        showManagement()
        workspace.selectShortcut(tool, account: account)
    }

    /// The management window, with the question it asks when it is closed during a command.
    func showRunningCommand() {
        showManagement()
        _ = tools.windowShouldClose(tools.window)
    }

    func toggle() {
        if panel.isVisible { panel.orderOut(nil) } else { showPanel() }
    }

    func showPanel() {
        if panel.isVisible {
            panel.presentForInteraction()
            return
        }
        model.query = ""
        model.focusedAccount = nil
        let anchor = icon?.window
        if let screen = anchor?.screen ?? NSScreen.main {
            panel.setFrame(
                SwitcherPanel.frame(below: anchor?.frame, on: screen.frame, visible: screen.visibleFrame),
                display: true)
        }
        panel.presentForInteraction()
        Task { await model.refresh() }
    }

    func windowDidResignKey(_ notification: Notification) {
        // A click on the icon is handled by toggle itself.
        if icon?.window?.frame.contains(NSEvent.mouseLocation) != true {
            panel.orderOut(nil)
        }
    }
}

extension NSWindow {
    /// A nonactivating panel can otherwise take keyboard input even from a
    /// host that is prohibited from activating (such as a hidden UI test).
    func presentForInteraction() {
        guard NSApp.activationPolicy() != .prohibited else {
            orderBack(nil)
            return
        }
        makeKeyAndOrderFront(nil)
        if !styleMask.contains(.nonactivatingPanel) { NSApp.activate() }
    }
}

@MainActor
final class SwitcherPanel: NSPanel {
    private let model: SwitcherModel
    override var canBecomeKey: Bool { NSApp.activationPolicy() != .prohibited }

    /// Below the icon, or in the middle when there is none or macOS had no room for it in the
    /// menu bar. It then keeps the icon outside the screen.
    static func frame(below icon: NSRect?, on screen: NSRect, visible: NSRect) -> NSRect {
        let area = visible.insetBy(dx: 8, dy: 6)
        let size = CGSize(width: min(586, area.width), height: min(634, area.height))
        let icon = icon.flatMap { screen.intersects($0) ? $0 : nil }
        let center = icon?.midX ?? area.midX
        let x = max(area.minX, min(center - size.width / 2, area.maxX - size.width))
        return NSRect(x: x, y: area.maxY - size.height, width: size.width, height: size.height)
    }

    // The borderless panel has no close button. Cmd-W should dismiss it
    // exactly like Escape, leaving the app and pending operations alive.
    override func performClose(_ sender: Any?) { orderOut(sender) }

    override func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        if menuItem.action == #selector(NSWindow.performClose(_:)) { return isVisible }
        return super.validateMenuItem(menuItem)
    }

    init(model: SwitcherModel) {
        self.model = model
        super.init(
            contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered, defer: false
        )
        title = "共用登入"
        level = .popUpMenu
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .transient]
    }

    override func sendEvent(_ event: NSEvent) {
        // Only handle unmodified keys delivered to this panel. Let input methods
        // handle arrows and Escape while someone is composing Chinese text.
        if event.type == .keyDown,
           event.modifierFlags.intersection([.command, .option, .control, .shift]).isEmpty,
           (firstResponder as? NSTextInputClient)?.hasMarkedText() != true {
            switch Int(event.keyCode) {
            case kVK_Escape: orderOut(nil); return
            case kVK_DownArrow: model.moveFocus(.next); return
            case kVK_UpArrow: model.moveFocus(.previous); return
            default: break
            }
        }
        super.sendEvent(event)
    }
}
