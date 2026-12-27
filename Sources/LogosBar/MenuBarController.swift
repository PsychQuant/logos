import AppKit
import Carbon.HIToolbox
import SwiftUI

@MainActor
final class MenuBarController: NSObject, NSWindowDelegate {
    private let item: NSStatusItem?
    let panel: SwitcherPanel
    private let model: SwitcherModel
    private let workspace: ToolWorkspace
    private var management: ToolWindowController?
    var tools: ToolWindowController {
        if let management { return management }
        let controller = ToolWindowController(workspace: workspace)
        management = controller
        return controller
    }
    var loginStatus: SwitcherModel.Status { model.status }
    private var shortcut: SwitchHotKey?

    init(model: SwitcherModel, item: NSStatusItem? = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)) {
        self.model = model
        self.item = item
        workspace = ToolWorkspace(switcher: model)
        panel = SwitcherPanel(model: model)
        super.init()

        let button = item?.button
        button?.image = NSImage(systemSymbolName: "arrow.triangle.2.circlepath", accessibilityDescription: "Logos Switch")
        button?.toolTip = "Logos Switch"
        button?.target = self
        button?.action = #selector(toggle)
        if item != nil { shortcut = SwitchHotKey { [weak self] in self?.toggle() } }
        panel.delegate = self
        let view = SwitcherView(workspace: workspace, hasShortcut: shortcut != nil, shortcut: { [weak self] tool, account in
            self?.showShortcut(tool, account: account)
        }) { [weak self] account in
            self?.showManagement(account)
        }
        panel.contentView = NSHostingView(rootView: view)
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

    func reopen() {
        if management?.shouldResume == true {
            showManagement()
        } else {
            showPanel()
        }
    }

    @objc func toggle() {
        if panel.isVisible { panel.orderOut(nil) } else { showPanel() }
    }

    func showPanel() {
        if panel.isVisible {
            panel.presentForInteraction()
            return
        }
        model.query = ""
        model.focusedAccount = nil
        let anchor = item?.button?.window
        if let screen = anchor?.screen ?? NSScreen.main {
            let area = screen.visibleFrame.insetBy(dx: 8, dy: 6)
            let size = CGSize(width: min(586, area.width), height: min(634, area.height))
            let center = anchor?.frame.midX ?? area.midX
            let x = max(area.minX, min(center - size.width / 2, area.maxX - size.width))
            panel.setFrame(NSRect(x: x, y: area.maxY - size.height, width: size.width, height: size.height),
                           display: true)
        }
        panel.presentForInteraction()
        Task { await model.refresh() }
    }

    func windowDidResignKey(_ notification: Notification) {
        // A click on the status button is handled by toggle itself.
        if item?.button?.window?.frame.contains(NSEvent.mouseLocation) != true {
            panel.orderOut(nil)
        }
    }

    isolated deinit {
        if let item { NSStatusBar.system.removeStatusItem(item) }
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
        title = "Logos Switch"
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
