import Foundation
import Testing
@testable import Logos

/// What the user reads when `claude` ends is its exit code, not the status word of the system.
@Suite("Process status")
struct ProcessStatusTests {

    /// Ends a real process, so that the status is what the system makes of it.
    private func status(of script: String) throws -> Int32 {
        var pid: pid_t = 0
        var arguments = ["/bin/sh", "-c", script].map { strdup($0) } + [nil]
        defer { arguments.forEach { free($0) } }
        try #require(posix_spawn(&pid, "/bin/sh", nil, nil, &arguments, nil) == 0)
        var status: Int32 = 0
        #expect(waitpid(pid, &status, 0) == pid)
        return status
    }

    // spectra-scenario: agent-sessions / claude ends by itself / exit codes and a signal
    @Test("exit codes and a signal", arguments: [
        ("exit 0", 0), ("exit 1", 1), ("exit 143", 143), ("kill -9 $$", nil)
    ] as [(String, Int32?)])
    func exits(script: String, code: Int32?) throws {
        #expect(ProcessStatus.exitCode(of: try status(of: script)) == code)
    }
}
