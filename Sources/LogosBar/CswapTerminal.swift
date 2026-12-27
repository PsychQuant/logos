import AppKit
import SwiftTerm

/// Only the controller starts commands. Moving the view to another window does
/// not create a new process or change the current login.
@MainActor
final class CswapTerminal: NSView, @preconcurrency TerminalViewDelegate {
    enum Failure: Error { case busy, invalidCommand, unavailable }
    private let terminal: TerminalView
    private var session: TerminalSession?
    var isRunning: Bool { session != nil }

    override convenience init(frame: NSRect) {
        self.init(frame: frame, terminal: TerminalView(frame: frame))
    }

    init(frame: NSRect, terminal: TerminalView) {
        self.terminal = terminal
        super.init(frame: frame)
        terminal.frame = bounds
        terminal.autoresizingMask = [.width, .height]
        terminal.terminalDelegate = self
        addSubview(terminal)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    func start(
        executable: URL, arguments: [String], environment: [String: String], directory: URL,
        onExit: @escaping @MainActor (Int32?) -> Void
    ) throws {
        guard session == nil else { throw Failure.busy }
        var isDirectory: ObjCBool = false
        guard executable.isFileURL, executable.baseURL == nil, executable.lastPathComponent == "cswap",
              FileManager.default.fileExists(atPath: executable.path, isDirectory: &isDirectory), !isDirectory.boolValue,
              FileManager.default.isExecutableFile(atPath: executable.path),
              directory.isFileURL, directory.baseURL == nil,
              FileManager.default.fileExists(atPath: directory.path, isDirectory: &isDirectory), isDirectory.boolValue,
              !arguments.isEmpty, arguments.allSatisfy({ !$0.utf8.contains(0) }),
              environment.allSatisfy({ !$0.key.isEmpty && !$0.key.contains("=") && !$0.key.utf8.contains(0) && !$0.value.utf8.contains(0) })
        else { throw Failure.invalidCommand }

        var env = environment
        env["TERM"] = "xterm-256color"
        var size = windowSize
        guard let child = PseudoTerminalHelpers.fork(
            andExec: executable.path, args: [executable.path] + arguments,
            env: env.map { "\($0.key)=\($0.value)" }, currentDirectory: directory.path,
            desiredWindowSize: &size
        ) else { throw Failure.unavailable }

        let pid = child.pid
        guard fcntl(child.masterFd, F_SETFL, O_NONBLOCK) == 0,
              fcntl(child.masterFd, F_SETFD, FD_CLOEXEC) == 0 else {
            close(child.masterFd)
            DispatchQueue.global(qos: .utility).async { _ = Self.waitForExit(pid) }
            throw Failure.unavailable
        }
        terminal.getTerminal().resetToInitialState()
        session = TerminalSession(descriptor: child.masterFd, display: terminal,
                                  loginPID: arguments.first == "login" ? pid : nil,
                                  browser: arguments.contains("--browser"))
        // A PTY EOF does not indicate exit. Reap exactly once, even after the
        // window is released. Drain any final output before enabling another run.
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let code = Self.waitForExit(pid)
            DispatchQueue.main.async { [weak self] in
                self?.session?.drain()
                self?.session = nil
                onExit(code)
            }
        }
    }

    private nonisolated static func waitForExit(_ pid: pid_t) -> Int32? {
        var status: Int32 = 0
        var result: pid_t
        repeat { result = waitpid(pid, &status, 0) } while result < 0 && errno == EINTR
        // Darwin's WIFEXITED and WEXITSTATUS function-like macros are unavailable in Swift.
        return result == pid && status & 0x7f == 0 ? (status >> 8) & 0xff : nil
    }

    func focusInput() {
        window?.makeFirstResponder(terminal)
    }

    func interrupt() {
        guard let session else { return }
        // A login may put its PTY in raw mode, where 0x03 is just input.
        // Signal only this forkpty child's own foreground group, including
        // the waiting Claude Code sign-in. Let cswap clean up on SIGINT.
        if let pid = session.loginPID, pid > 1, pid != getpgrp(),
           tcgetpgrp(session.descriptor) == pid, getpgid(pid) == pid,
           killpg(pid, SIGINT) == 0 { return }
        session.send([3])
    }

    /// SwiftTerm joins soft wraps while preserving real line breaks. Only inspect
    /// the visible prompt on an explicit copy request, never on terminal output.
    func copyLoginLink(write: (String) -> Bool) -> Bool {
        guard session?.manualLogin == true else { return false }
        let screen = terminal.getTerminal()
        let top = screen.getTopVisibleRow()
        let text = screen.getText(start: Position(col: 0, row: top),
                                  end: Position(col: screen.cols, row: top + screen.rows - 1))
        let candidates = text.split(whereSeparator: \.isWhitespace).filter { part in
            guard part.hasPrefix("https://"), let url = Self.webLink(String(part)),
                  let host = url.host?.lowercased(),
                  ["claude.ai", "claude.com", "platform.claude.com", "console.anthropic.com"].contains(host),
                  url.port == nil, url.fragment == nil,
                  url.path == "/oauth/authorize" || (host == "claude.com" && url.path == "/cai/oauth/authorize"),
                  let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems
            else { return false }
            // code=true selects the manual flow. A returned code must never
            // become part of the link copied by this button.
            let keys = Set(items.map { $0.name.lowercased() })
            return keys.isSuperset(of: ["client_id", "state"])
                && keys.isDisjoint(with: ["token", "access_token", "refresh_token", "id_token"])
                && items.allSatisfy { $0.name.lowercased() != "code" || $0.value == "true" }
        }
        guard candidates.count == 1, let link = candidates.first else { return false }
        return write(String(link))
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard window?.firstResponder === terminal,
              event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command
        else { return super.performKeyEquivalent(with: event) }
        switch event.charactersIgnoringModifiers?.lowercased() {
        case "c":
            if terminal.getSelection()?.isEmpty == false { terminal.copy(self) }
        case "v": terminal.paste(self)
        default: return super.performKeyEquivalent(with: event)
        }
        return true
    }

    private var windowSize: winsize {
        let buffer = terminal.getTerminal()
        return winsize(ws_row: UInt16(clamping: max(buffer.rows, 1)),
                       ws_col: UInt16(clamping: max(buffer.cols, 1)),
                       ws_xpixel: UInt16(clamping: Int(terminal.bounds.width)),
                       ws_ypixel: UInt16(clamping: Int(terminal.bounds.height)))
    }

    func sizeChanged(source: TerminalView, newCols: Int, newRows: Int) {
        guard let session else { return }
        var size = windowSize
        _ = PseudoTerminalHelpers.setWinSize(masterPtyDescriptor: session.descriptor, windowSize: &size)
    }

    func send(source: TerminalView, data: ArraySlice<UInt8>) { session?.send(data) }

    // OSC 52 always stays disabled. User shortcuts above use AppKit's edit actions.
    func clipboardRead(source: TerminalView) -> Data? { nil }
    func clipboardCopy(source: TerminalView, content: Data) {}
    func setTerminalTitle(source: TerminalView, title: String) {}
    func hostCurrentDirectoryUpdate(source: TerminalView, directory: String?) {}
    func scrolled(source: TerminalView, position: Double) {}
    func rangeChanged(source: TerminalView, startY: Int, endY: Int) {}

    func requestOpenLink(source: TerminalView, link: String, params: [String: String]) {
        guard let url = Self.webLink(link) else { return }
        NSWorkspace.shared.open(url)
    }

    static func webLink(_ link: String) -> URL? {
        guard let url = URL(string: link), url.scheme?.lowercased() == "https",
              url.host?.isEmpty == false, url.user == nil, url.password == nil else { return nil }
        return url
    }
}

@MainActor
private final class TerminalSession {
    private let display: TerminalView
    let loginPID: pid_t?
    let manualLogin: Bool
    private let reader: DispatchSourceRead
    private let owner: FileHandle
    private var writer: DispatchSourceWrite?
    private var pending = Data()
    var descriptor: Int32 { owner.fileDescriptor }

    init(descriptor: Int32, display: TerminalView, loginPID: pid_t?, browser: Bool) {
        self.display = display
        self.loginPID = loginPID
        self.manualLogin = loginPID != nil && !browser
        self.owner = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        reader = DispatchSource.makeReadSource(fileDescriptor: descriptor, queue: .main)
        reader.setEventHandler { [weak self] in MainActor.assumeIsolated { self?.drain() } }
        reader.setCancelHandler { [owner] in withExtendedLifetime(owner) {} }
        reader.activate()
    }

    isolated deinit {
        reader.cancel()
        writer?.cancel()
    }

    func drain() {
        var buffer = [UInt8](repeating: 0, count: 16384)
        // Bound each pass so a continuous stream cannot monopolize the main actor.
        for _ in 0..<8 {
            let count = read(descriptor, &buffer, buffer.count)
            if count < 0 && errno == EINTR { continue }
            if count < 0 && errno == EAGAIN { return }
            guard count > 0 else { reader.cancel(); return }
            display.feed(byteArray: buffer.prefix(count))
        }
    }

    func send(_ bytes: ArraySlice<UInt8>) {
        guard !bytes.isEmpty else { return }
        pending.append(contentsOf: bytes)
        guard writer == nil else { return }
        let source = DispatchSource.makeWriteSource(fileDescriptor: descriptor, queue: .main)
        source.setEventHandler { [weak self] in MainActor.assumeIsolated { self?.flush() } }
        source.setCancelHandler { [owner] in withExtendedLifetime(owner) {} }
        writer = source
        source.activate()
    }

    private func flush() {
        let count = pending.withUnsafeBytes { write(descriptor, $0.baseAddress, $0.count) }
        if count < 0 && (errno == EAGAIN || errno == EINTR) { return }
        if count > 0 { pending.removeFirst(count) }
        if count <= 0 || pending.isEmpty {
            writer?.cancel()
            writer = nil
            pending = Data()
        }
    }
}
