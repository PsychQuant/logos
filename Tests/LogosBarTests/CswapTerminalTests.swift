import AppKit
import SwiftTerm
import Testing
@testable import LogosBar

/// Run in an isolated test process with a window server and no real clipboard access.
@MainActor
@Suite(.serialized, .enabled(if: ProcessInfo.processInfo.environment["LOGOS_SWITCH_TERMINAL_UI"] == "1"))
struct CswapTerminalTests {
    private let frame = NSRect(x: 0, y: 0, width: 720, height: 320)

    private func withTerminal(_ check: @MainActor (CswapTerminal, TestDisplay, NSPanel) async throws -> Void) async throws {
        let app = NSApplication.shared
        let policy = app.activationPolicy()
        app.setActivationPolicy(.prohibited)
        defer { app.setActivationPolicy(policy) }
        let window = NSPanel(contentRect: frame, styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        let display = TestDisplay(frame: frame)
        let view = CswapTerminal(frame: frame, terminal: display)
        window.contentView = view
        defer { window.close() }
        try await check(view, display, window)
    }

    private func wait(for condition: () -> Bool) async throws {
        let limit = ContinuousClock.now + .seconds(4)
        while !condition(), ContinuousClock.now < limit {
            try await Task.sleep(for: .milliseconds(10))
        }
        try #require(condition())
    }

    // spectra-scenario: cswap-management / Complete an interactive task
    @Test func anAnswerReachesTheCommandAndTheListIsReadOnce() async throws {
        let fake = try FakeCswap(script: #"""
            printf '%s\n' "$*" >> "$0.events"
            case "$*" in
              status) stty -echo; echo prompt-ready; read -r -t 10 value; [ "$value" = sample ] || exit 26 ;;
              *) printf '{"schemaVersion":1,"activeAccountNumber":null,"accounts":[]}\n' ;;
            esac
            """#)
        let workspace = ToolWorkspace(switcher: SwitcherModel { CswapClient(executable: fake.executable) })
        workspace.select(.status)
        let run = Task { await workspace.runInTerminal { _ in true } }
        defer { workspace.interrupt() }
        try await wait { workspace.terminal?.isRunning == true }
        let display = try #require(workspace.terminal?.subviews.first as? TerminalView)
        try await wait { display.containsText("prompt-ready") }
        display.send(txt: "sample\r")
        await run.value
        #expect(workspace.result == .completed)
        #expect(!display.containsText("sample"))
        #expect(try String(contentsOf: fake.executable.appendingPathExtension("events"), encoding: .utf8)
                == "status\nlist --json\n")
    }

    @Test func promptInputResizeAndExit() async throws {
        let fake = try FakeCswap(script: #"""
            [ -t 0 ] && [ -t 1 ] && [ -t 2 ] || exit 21
            [ "$TERM" = xterm-256color ] && [ "$DEMO" = isolated ] || exit 22
            [ "$1" = login ] && [ "$2" = 4 ] && [ "$3" = '$(printf ignored); *' ] || exit 23
            [ "$(pwd -P)" = "$(cd "$(dirname "$0")" && pwd -P)" ] || exit 24
            stty -echo
            before=$(stty size)
            echo "prompt-ready"
            read -r value || exit 25
            [ "$value" = "sample" ] || exit 26
            [ "$(stty size)" != "$before" ] || exit 27
            echo "task-complete"
            exit 37
            """#)
        try await withTerminal { view, display, window in
            var exits = [Int32?]()
            try view.start(executable: fake.executable, arguments: ["login", "4", "$(printf ignored); *"],
                           environment: ["PATH": "/usr/bin:/bin", "DEMO": "isolated"], directory: fake.directory) {
                exits.append($0)
            }
            view.focusInput()
            #expect(window.firstResponder === display)
            try await wait { display.containsText("prompt-ready") }
            #expect(view.isRunning)
            #expect(exits.isEmpty)
            #expect(throws: (any Error).self) {
                try view.start(executable: fake.executable, arguments: [], environment: [:],
                               directory: fake.directory) { _ in Issue.record("Duplicate completion") }
            }
            window.setContentSize(NSSize(width: 500, height: 240))
            view.layoutSubtreeIfNeeded()
            display.send(txt: "sample\r")
            try await wait { !exits.isEmpty }
            #expect(exits == [37])
            #expect(!view.isRunning)
            #expect(display.containsText("task-complete"))
            #expect(!display.containsText("sample"))
        }
    }

    @Test func interruptWaitsForExitThenAllowsReuse() async throws {
        let fake = try FakeCswap(script: #"""
            if [ "$1" = second ]; then echo restarted; exit 0; fi
            trap 'echo interrupted; /bin/sleep 0.15; exit 42' INT
            echo waiting
            read -r ignored
            """#)
        try await withTerminal { view, display, window in
            var exits = [Int32?]()
            try view.start(executable: fake.executable, arguments: ["first"], environment: [:],
                           directory: fake.directory) { exits.append($0) }
            try await wait { display.containsText("waiting") }
            window.contentView = nil
            window.contentView = view
            view.interrupt()
            try await wait { display.containsText("interrupted") }
            #expect(view.isRunning)
            #expect(exits.isEmpty)
            try await wait { !exits.isEmpty }
            #expect(exits == [42])
            try view.start(executable: fake.executable, arguments: ["second"], environment: [:],
                           directory: fake.directory) { exits.append($0) }
            try await wait { exits.count == 2 }
            #expect(exits == [42, 0])
            #expect(!display.containsText("waiting"))
            #expect(display.containsText("restarted"))
        }
    }

    // spectra-scenario: cswap-login-recovery / Interrupt only the login terminal
    @Test func interruptLoginWithDisabledControlCharactersLeavesOtherTerminalAlone() async throws {
        let fake = try FakeCswap(script: #"""
            set -e
            /bin/stty -isig
            trap 'echo cancelled; exit 47' INT
            echo waiting
            read -r value
            echo "finished"
            """#)
        try await withTerminal { first, a, _ in
            try await withTerminal { other, b, _ in
                var ended = [Int32?]()
                try first.start(executable: fake.executable, arguments: ["login","4","--browser"],
                                environment: [:], directory: fake.directory) { ended.append($0) }
                try other.start(executable: fake.executable, arguments: ["run","5"],
                                environment: [:], directory: fake.directory) { ended.append($0) }
                defer { a.send(txt: "stop\r"); b.send(txt: "stop\r") }
                try await wait { a.containsText("waiting") && b.containsText("waiting") }
                first.interrupt()
                try await wait { !first.isRunning }
                #expect(a.containsText("cancelled"))
                #expect(ended == [47])
                #expect(other.isRunning)
                #expect(!b.containsText("cancelled"))
                b.send(txt: "done\r")
                try await wait { !other.isRunning }
                #expect(b.containsText("finished"))
                #expect(ended == [47, 0])
            }
        }
    }

    // spectra-scenario: cswap-login-recovery / Copy a manual link
    @Test func copyOnlyTheWrappedManualAuthorizationLink() async throws {
        let fake = try FakeCswap(script: #"""
            printf 'ignored https://example.org/oauth/authorize?client_id=demo&state=test\n'
            printf 'https://claude.ai/oauth/authorize?code=not-a-link&client_id=demo&state=test\n'
            printf 'https://claude.com/cai/oauth/authorize?client_id=demo&state=test&access_token=sample\n'
            echo 'waiting'
            read -r input
            printf 'Sign in:\n\033[36m%s\033[0m\nCode: sample-only\n' "$DEMO_LINK"
            read -r input
            """#)
        let link = "https://claude.com/cai/oauth/authorize?code=true&client_id=demo&response_type=code&redirect_uri=https%3A%2F%2Fexample.org%2Fdone&state="
            + String(repeating: "abcdef", count: 48)
        let alternate = "https://claude.ai/oauth/authorize?client_id=demo&state=test"
        try await withTerminal { view, display, _ in
            var copied: [String] = []
            let copy = { view.copyLoginLink { text in copied.append(text); return true } }
            for arguments in [["login", "4"], ["login", "4", "--browser"], ["help"], ["login"]] {
                let target = arguments.count == 1 && arguments.first == "login" ? alternate : link
                try view.start(executable: fake.executable, arguments: arguments,
                               environment: ["DEMO_LINK": target], directory: fake.directory) { _ in }
                try await wait { display.containsText("waiting") }
                #expect(!copy())
                display.send(txt: "print\r")
                try await wait { display.containsText("sample-only") }
                #expect(display.getTerminal().cols < link.count)
                #expect(copy() == (arguments == ["login", "4"] || arguments == ["login"]))
                display.send(txt: "finish\r")
                try await wait { !view.isRunning }
                #expect(!copy())
            }
            #expect(copied == [link, alternate])
        }
    }

    @Test func onlyUserShortcutsCopyAndPaste() async throws {
        try await withTerminal { view, display, window in
            view.focusInput()
            let delegate = try #require(display.terminalDelegate)
            #expect(delegate.clipboardRead(source: display) == nil)
            delegate.clipboardCopy(source: display, content: Data("ignored".utf8))
            #expect(display.actions.isEmpty)
            for (letter, code) in [("c", UInt16(8)), ("v", 9)] {
                let key = try #require(NSEvent.keyEvent(
                    with: .keyDown, location: .zero, modifierFlags: .command, timestamp: 0,
                    windowNumber: window.windowNumber, context: nil, characters: letter,
                    charactersIgnoringModifiers: letter, isARepeat: false, keyCode: code))
                if letter == "c" {
                    #expect(view.performKeyEquivalent(with: key))
                    #expect(display.actions.isEmpty)
                    display.feed(text: "manual selection")
                    display.selectAll()
                    #expect(display.getSelection()?.contains("manual selection") == true)
                }
                #expect(view.performKeyEquivalent(with: key))
            }
            #expect(display.actions == ["copy", "paste"])
        }
    }

    @Test func closingLastOwnerReleasesTerminalAndReapsChild() async throws {
        let app = NSApplication.shared
        let policy = app.activationPolicy()
        app.setActivationPolicy(.prohibited)
        defer { app.setActivationPolicy(policy) }
        let fake = try FakeCswap(script: #"""
            echo $$ > "$0.pid"
            echo waiting
            read -r ignored
            """#)
        let window = NSPanel(contentRect: frame, styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        var view: CswapTerminal? = CswapTerminal(frame: frame)
        let released = { [weak view] in view == nil }
        window.contentView = view
        var exits = [Int32?]()
        try view?.start(executable: fake.executable, arguments: ["login"], environment: [:],
                        directory: fake.directory) { exits.append($0) }
        let pidFile = fake.executable.appendingPathExtension("pid")
        try await wait { FileManager.default.fileExists(atPath: pidFile.path) }
        let text = try String(contentsOf: pidFile, encoding: .utf8)
        let pid = try #require(Int32(text.trimmingCharacters(in: .whitespacesAndNewlines)))
        window.close()
        window.contentView = nil
        view = nil
        try await wait(for: released)
        try await wait { !exits.isEmpty }
        #expect(exits.count == 1)
        #expect(kill(pid, 0) == -1 && errno == ESRCH)
    }

    @Test func quickExitsDoNotLoseOutputOrRepeatCallbacks() async throws {
        let fake = try FakeCswap(script: #"""
            if [ "$1" = signal ]; then kill -TERM $$; fi
            echo "completed-$1"
            exit "$1"
            """#)
        try await withTerminal { view, display, _ in
            var exits = [Int32?]()
            for number in [0, 7, 37, 130, 255] {
                try view.start(executable: fake.executable, arguments: [String(number)],
                               environment: [:], directory: fake.directory) { exits.append($0) }
                try await wait { !view.isRunning }
                #expect(display.containsText("completed-\(number)"))
            }
            try view.start(executable: fake.executable, arguments: ["signal"],
                           environment: [:], directory: fake.directory) { exits.append($0) }
            try await wait { !view.isRunning }
            #expect(exits == [0, 7, 37, 130, 255, nil])
        }
    }

    @Test func rejectInvalidLaunchAndUnsafeLinks() async throws {
        let fake = try FakeCswap(script: "exit 0")
        try await withTerminal { view, _, _ in
            for args in [[], ["login", "4\u{0}5"]] {
                #expect(throws: (any Error).self) {
                    try view.start(executable: fake.executable, arguments: args,
                                   environment: [:], directory: fake.directory) { _ in Issue.record("Unexpected completion") }
                }
            }
            let folder = fake.directory.appending(path: "invalid/cswap")
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            #expect(throws: (any Error).self) {
                try view.start(executable: folder, arguments: ["login"], environment: [:],
                               directory: fake.directory) { _ in Issue.record("Unexpected completion") }
            }
            #expect(!view.isRunning)
        }
        for link in ["javascript:void(0)", "file:///tmp/example", "https://", "https://user:secret@example.org"] {
            #expect(CswapTerminal.webLink(link) == nil)
        }
        #expect(CswapTerminal.webLink("https://example.org/")?.host == "example.org")
    }

    private final class TestDisplay: TerminalView {
        var actions: [String] = []
        override func copy(_ sender: Any) { actions.append("copy") }
        override func paste(_ sender: Any) { actions.append("paste") }
    }
}

private extension TerminalView {
    func containsText(_ text: String) -> Bool {
        String(decoding: getTerminal().getBufferAsData(), as: UTF8.self).contains(text)
    }
}
