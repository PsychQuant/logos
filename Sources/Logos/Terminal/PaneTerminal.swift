import AppKit
import LogoSwitch
import SwiftTerm

/// The terminal of a pane, with the process in it. It belongs to the session and not to a view,
/// so it lives on while no window shows it (#152).
@MainActor
protocol PaneTerminal: AnyObject {
    var onChunk: ([UInt8]) -> Void { get set }
    /// The exit status, or `nil` when there is none.
    var onExit: (Int32?) -> Void { get set }
    var onTitle: (String) -> Void { get set }
    /// The user clicked into the terminal.
    var onFocus: () -> Void { get set }
    var view: NSView? { get }

    /// Whether there is a process now. If not, `onExit` is not called.
    func start(_ config: ClaudeProcessConfig) -> Bool
    func send(_ bytes: [UInt8])
    func show(_ appearance: ResolvedTerminalAppearance)
    func focus()
    /// Both lead to `onExit` once the process is gone.
    func askToStop()
    func forceStop()
}

@MainActor
final class SwiftTermPaneTerminal: PaneTerminal {
    var onChunk: ([UInt8]) -> Void = { _ in }
    var onExit: (Int32?) -> Void = { _ in }
    var onTitle: (String) -> Void = { _ in }
    var onFocus: () -> Void = {}

    private let terminal: TeedLocalProcessTerminalView
    private let events = Events()
    private var shownAppearance: ResolvedTerminalAppearance?
    /// The process, for as long as its id cannot belong to another one.
    private var process: pid_t?

    var view: NSView? { terminal }

    init() {
        // `claude` lays out its first screen before the view has its place in a window.
        terminal = TeedLocalProcessTerminalView(frame: NSRect(x: 0, y: 0, width: 800, height: 480))
        // #78: this is the production creation site — inside an app-hosted `xcodebuild test` the
        // host app's real UI reaches here, so mark the view to skip the real Metal engagement.
        terminal.isHostedUnitTesting = HostedTestEnvironment.isHostedUnitTesting()
        // The view that shows this terminal decides what gets the focus.
        terminal.takesFocusWithMetal = false
        terminal.processDelegate = events
        events.onTitle = { [weak self] in self?.onTitle($0) }
        terminal.onChunk = { [weak self] in self?.onChunk($0) }
        terminal.onClick = { [weak self] in self?.onFocus() }
        terminal.onProcessTerminated = { [weak self] code in
            self?.process = nil
            self?.onExit(code.flatMap(ProcessStatus.exitCode(of:)))
        }
    }

    func start(_ config: ClaudeProcessConfig) -> Bool {
        terminal.startProcess(
            executable: config.executablePath,
            args: config.arguments,
            environment: config.environment.map { "\($0.key)=\($0.value)" },
            execName: nil,
            currentDirectory: config.workingDirectory)
        let id = terminal.process.shellPid
        if id > 0 { process = id }
        return process != nil
    }

    func send(_ bytes: [UInt8]) { terminal.process.send(data: bytes[...]) }

    func show(_ appearance: ResolvedTerminalAppearance) {
        TerminalThemeApplier.apply(appearance, replacing: shownAppearance, to: terminal)
        shownAppearance = appearance
    }

    func focus() { terminal.window?.makeFirstResponder(terminal) }

    /// Not `terminal.terminate()`: it also stops watching the process, so nobody would learn
    /// that it ended, and it would stay behind as a zombie.
    func askToStop() {
        if let process { kill(process, SIGTERM) }
    }

    func forceStop() {
        // The process leads a group of its own, and what it started ends with it.
        if let process { kill(-process, SIGKILL) }
    }

    /// `processDelegate` is not on the main actor by its type, but SwiftTerm calls it there.
    @MainActor
    private final class Events: @preconcurrency LocalProcessTerminalViewDelegate {
        var onTitle: (String) -> Void = { _ in }

        func setTerminalTitle(source: LocalProcessTerminalView, title: String) {
            onTitle(title)
        }

        func sizeChanged(source: LocalProcessTerminalView, newCols: Int, newRows: Int) {}
        func hostCurrentDirectoryUpdate(source: TerminalView, directory: String?) {}
        func processTerminated(source: TerminalView, exitCode: Int32?) {}
    }
}

/// How a process ended, as the system reports it.
enum ProcessStatus {
    /// `nil` when a signal ended the process. SwiftTerm hands on the status of `waitpid` as it is.
    static func exitCode(of status: Int32) -> Int32? {
        status & 0x7F == 0 ? (status >> 8) & 0xFF : nil
    }
}
