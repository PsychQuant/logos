import SwiftUI

private final class ManagementWindow: NSWindow {
    override var canBecomeKey: Bool { NSApp.activationPolicy() != .prohibited && super.canBecomeKey }
}

@MainActor
final class ToolWindowController: NSObject, NSWindowDelegate {
    let workspace: ToolWorkspace
    /// The question about the command that runs. It goes away with the command.
    private weak var closeSheet: NSWindow?
    // A hidden app may have no visible windows while its form is still open.
    private var presented = false
    var shouldResume: Bool { presented || window.isVisible || window.isMiniaturized || workspace.busy }
    let window: NSWindow = ManagementWindow(contentRect: NSRect(x: 0, y: 0, width: 1010, height: 675),
                          styleMask: [.titled, .closable, .resizable, .miniaturizable], backing: .buffered, defer: false)

    init(workspace: ToolWorkspace) {
        self.workspace = workspace
        super.init()
        window.title = "共用登入 · 管理"
        window.isReleasedWhenClosed = false
        window.isRestorable = false
        window.tabbingMode = .disallowed
        window.delegate = self
        let view = ManagementView(workspace: workspace, run: { [weak self] in self?.run() },
                                  choose: { [weak self] field in self?.choose(field) })
        window.contentView = NSHostingView(rootView: view)
        window.contentMinSize = NSSize(width: 850, height: 525)
        window.setContentSize(NSSize(width: 1010, height: 675))
        window.center()
        workspace.commandEnded = { [weak self] in self?.withdrawQuestion() }
    }

    func show(_ account: CswapIdentity?) {
        let wasOpen = shouldResume
        presented = true
        if window.isMiniaturized { window.deminiaturize(nil) }
        window.presentForInteraction()
        if !wasOpen || account != nil { prepare(account) }
        workspace.terminal?.focusInput()
    }

    /// Selecting a row prepares a form. Only the user's Start action runs it.
    func prepare(_ account: CswapIdentity?) {
        guard !workspace.busy else { return }
        workspace.reset()
        if let account {
            workspace.select(.relogin, account: account)
        }
    }

    func run() {
        guard !workspace.busy else { return }
        Task {
            guard !workspace.busy else { return }
            await workspace.runInTerminal { [weak self] text in
                guard let self else { return false }
                let alert = NSAlert()
                alert.messageText = self.workspace.tool.title
                alert.informativeText = text
                alert.alertStyle = .warning
                alert.addButton(withTitle: "取消")
                alert.addButton(withTitle: "確認執行")
                alert.window.preventsApplicationTerminationWhenModal = false
                return await alert.beginSheetModal(for: self.window) == .alertSecondButtonReturn
            }
            withdrawQuestion()
        }
    }

    /// The command can finish, or the panel can cancel it, while the window is asking whether to
    /// interrupt it. Then there is nothing left to ask.
    private func withdrawQuestion() {
        guard let sheet = closeSheet, window.attachedSheet === sheet else { return }
        closeSheet = nil
        window.endSheet(sheet, returnCode: .alertFirstButtonReturn)
    }

    static func filePanel(for kind: ToolField.Kind) -> NSSavePanel? {
        let panel = makeFilePanel(for: kind)
        // Nothing runs while the user picks a file.
        panel?.preventsApplicationTerminationWhenModal = false
        return panel
    }

    private static func makeFilePanel(for kind: ToolField.Kind) -> NSSavePanel? {
        switch kind {
        case .directory, .openFile:
            let picker = NSOpenPanel()
            picker.canChooseDirectories = kind == .directory
            picker.canChooseFiles = kind == .openFile
            picker.allowsMultipleSelection = false
            return picker
        case .saveFile:
            let picker = NSSavePanel()
            picker.nameFieldStringValue = "accounts.cswap"
            return picker
        default: return nil
        }
    }

    private func choose(_ field: ToolField) {
        guard let picker = Self.filePanel(for: field.kind) else { return }
        let tool = workspace.tool
        picker.beginSheetModal(for: window) { [weak self] response in
            guard response == .OK, let url = picker.url else { return }
            self?.fill(field, of: tool, with: url)
        }
    }

    /// The panel can show another form while the user picks a file for this one.
    func fill(_ field: ToolField, of tool: CswapTool, with url: URL) {
        guard workspace.tool == tool, workspace.fields.contains(where: { $0.id == field.id }) else { return }
        workspace.set(field.id, to: url.path)
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        guard workspace.busy else { return true }
        guard sender.attachedSheet == nil else { return false }
        // Only the accounts are read again.
        guard workspace.isCommitted else { return true }
        let alert = NSAlert()
        if let phase = workspace.loginPhase {
            guard phase.canCancel else { return false }
            alert.messageText = "要取消這次登入嗎？"
            alert.informativeText = "取消後可以重新選擇登入方式。請關閉先前的瀏覽器授權分頁。"
            alert.addButton(withTitle: "繼續登入")
            alert.addButton(withTitle: phase.cancelTitle)
            let sheet = question(alert)
            alert.beginSheetModal(for: sender) { [weak self, weak sheet] response in
                guard let self, let sheet, self.closeSheet === sheet else { return }
                self.closeSheet = nil
                if response == .alertSecondButtonReturn { self.workspace.interrupt() }
            }
            return false
        }
        alert.messageText = "操作仍在進行"
        alert.informativeText = "請先完成操作，或傳送 Ctrl-C 要求中斷。程序結束前會保留這個視窗。"
        alert.addButton(withTitle: "繼續操作")
        if workspace.terminal?.isRunning == true { alert.addButton(withTitle: "傳送中斷") }
        let sheet = question(alert)
        alert.beginSheetModal(for: sender) { [weak self, weak sheet] response in
            guard let self, let sheet, self.closeSheet === sheet else { return }
            self.closeSheet = nil
            if response == .alertSecondButtonReturn { self.workspace.interrupt() }
        }
        return false
    }

    /// macOS keeps the whole app from quitting while it has a sheet. `SharedLogin` decides that.
    private func question(_ alert: NSAlert) -> NSWindow {
        closeSheet = alert.window
        alert.window.preventsApplicationTerminationWhenModal = false
        return alert.window
    }

    func windowWillClose(_ notification: Notification) {
        presented = false
        workspace.reset()
    }
}
