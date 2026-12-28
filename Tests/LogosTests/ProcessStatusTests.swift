import Foundation
import Testing
@testable import Logos

/// What the user reads when `claude` ends is its exit code, not the status word of the system.
@Suite("Process status")
@MainActor
struct ProcessStatusTests {

    /// Ends a real process, so that the status is what the system makes of it.
    private func status(of script: String) throws -> Int32 {
        var pid: pid_t = 0
        var arguments: [UnsafeMutablePointer<CChar>?] = ["/bin/sh", "-c", script].map { strdup($0) }
        arguments.append(nil)
        defer { arguments.forEach { free($0) } }
        try #require(posix_spawn(&pid, "/bin/sh", nil, nil, &arguments, nil) == 0)
        var status: Int32 = 0
        #expect(waitpid(pid, &status, 0) == pid)
        return status
    }

    // spectra-scenario: agent-sessions / claude ends by itself / exit codes and a signal
    @Test("exit codes and a signal", arguments: [
        ("exit 0", 0, "claude ended"),
        ("exit 1", 1, "claude ended unexpectedly (1)"),
        ("exit 143", 143, "claude ended unexpectedly (143)"),
        ("kill -9 $$", nil, "claude ended unexpectedly (signal)")
    ] as [(String, Int32?, String)])
    func exits(script: String, code: Int32?, shown: String) async throws {
        let bench = SessionBench()
        defer { bench.remove() }
        let account = try bench.account("a")
        bench.store.openProject(at: try bench.folder("alpha"), in: account)
        let session = try #require(await bench.show(account).first)
        let decoded = ProcessStatus.exitCode(of: try status(of: script))
        #expect(decoded == code)
        bench.terminals[0].onExit(decoded)
        #expect(session.sessionState.exitCode == code)
        #expect(PaneEndedView.title(of: session.sessionState)._resolveText(in: .init()) == shown)
    }
}
