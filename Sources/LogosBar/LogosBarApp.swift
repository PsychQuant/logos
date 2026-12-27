import AppKit

@main
@MainActor
final class LogosBarApp: NSObject, NSApplicationDelegate {
    private var controller: MenuBarController?

    init(controller: MenuBarController? = nil) {
        self.controller = controller
        super.init()
    }

    static func terminationReply(for status: SwitcherModel.Status) -> NSApplication.TerminateReply {
        status.isBusy ? .terminateCancel : .terminateNow
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        Self.terminationReply(for: controller?.loginStatus ?? .idle)
    }

    static func main() {
        let app = NSApplication.shared
        let delegate = LogosBarApp()
        app.setActivationPolicy(.regular)
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }

    func applicationWillFinishLaunching(_ notification: Notification) {
        let main = NSMenu()
        func submenu(_ name: String) -> NSMenu {
            let menu = NSMenu(title: name)
            let item = main.addItem(withTitle: name, action: nil, keyEquivalent: "")
            item.submenu = menu
            return menu
        }

        let app = submenu("Logos Switch")
        app.addItem(withTitle: "關於 Logos Switch", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        app.addItem(.separator())
        app.addItem(withTitle: "隱藏 Logos Switch", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        app.addItem(withTitle: "結束 Logos Switch", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")

        let edit = submenu("編輯")
        edit.addItem(withTitle: "剪下", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "複製", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "貼上", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "全選", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")

        let windows = submenu("視窗")
        windows.addItem(withTitle: "顯示帳號面板", action: #selector(showPanel), keyEquivalent: "").target = self
        windows.addItem(withTitle: "管理…", action: #selector(showManagement), keyEquivalent: "").target = self
        windows.addItem(.separator())
        windows.addItem(withTitle: "縮到最小", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        windows.addItem(withTitle: "關閉視窗", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        NSApp.mainMenu = main
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationDidFinishLaunching(_ notification: Notification) {
        if controller == nil { controller = MenuBarController(model: SwitcherModel()) }
        // The installer starts the app in the background. Keep the account
        // list private until the user brings the app to the foreground.
        if NSApp.isActive { controller?.showPanel() }
    }

    @objc private func showPanel() { controller?.showPanel() }
    @objc private func showManagement() { controller?.showManagement() }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        // AppKit's visible-window hint omits panels and minimized windows.
        controller?.reopen()
        return false
    }

    func applicationWillTerminate(_ notification: Notification) {
        controller = nil
    }
}
