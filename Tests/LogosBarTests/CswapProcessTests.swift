import Foundation
import Testing
@testable import LogosBar

@Suite struct CswapProcessTests {
    @Test(arguments: [
        (CswapCommand.list, ["list", "--json"]),
        (.limitSettings, ["config", "list", "--json"]),
        (.preview, ["auto", "--once", "--dry-run", "--json"]),
        (.switchAccount(7), ["switch", "7", "--json"]),
    ])
    func onlyFixedArguments(_ command: CswapCommand, expected: [String]) async throws {
        let fake = try FakeCswap(script: #"""
            printf '%s\n' "$@"
            echo "private@example.org" >&2
            exit 3
            """#)
        defer { withExtendedLifetime(fake) {} }
        let output = try await CswapClient(executable: fake.executable).perform(command)
        #expect(output.exitCode == 3)
        #expect(String(decoding: output.data, as: UTF8.self) == expected.joined(separator: "\n") + "\n")
    }

    @Test(arguments: [0, -1, Int.min])
    func invalidNumbersCannotStartAProcess(_ number: Int) async throws {
        let fake = try FakeCswap(script: #"touch "$0.started""#)
        await #expect(throws: CswapProcessError.invalidTarget) {
            try await CswapClient(executable: fake.executable).perform(.switchAccount(number))
        }
        #expect(!FileManager.default.fileExists(atPath: fake.executable.path + ".started"))
    }

    @Test func resolverUsesOnlyKnownAbsoluteLocations() {
        var visited = [String]()
        let home = URL(filePath: "/Users/test")
        let missing = CswapClient.resolve(home: home) { visited.append($0.path); return false }
        #expect(missing == nil)
        #expect(visited == ["/Users/test/.local/bin/cswap", "/opt/homebrew/bin/cswap", "/usr/local/bin/cswap"])
        #expect(CswapClient.resolve(home: home) { _ in true }?.path == "/Users/test/.local/bin/cswap")
    }

    // spectra-scenario: account-credential-isolation / A custom profile is inherited
    @Test func cleanLoginEnvironmentAndNoInput() async throws {
        // Nothing else in this test process reads them.
        let inherited = ["CLAUDE_CONFIG_DIR", "CLAUDE_SECURESTORAGE_CONFIG_DIR", "ANTHROPIC_BASE_URL",
                         "ANTHROPIC_API_KEY", "ANTHROPIC_AUTH_TOKEN", "CLAUDE_CODE_OAUTH_TOKEN",
                         "CSWAP_LOGOS_TEST", "PYTHONPATH", "DYLD_LOGOS_TEST"]
        let before = ProcessInfo.processInfo.environment
        inherited.forEach { setenv($0, "/nonexistent", 1) }
        defer {
            for name in inherited {
                if let value = before[name] { setenv(name, value, 1) } else { unsetenv(name) }
            }
        }
        try #require(inherited.allSatisfy { ProcessInfo.processInfo.environment[$0] == "/nonexistent" })
        let fake = try FakeCswap(script: #"""
            if read -r ignored; then exit 1; fi
            if /usr/bin/env | /usr/bin/grep -Eq '^(ANTHROPIC_|CLAUDE_|CSWAP_|PYTHONPATH=|DYLD_|SWIFT_EXEC=)'; then exit 2; fi
            [ "$PWD" = "$HOME" ] || exit 3
            printf '%s' "$HOME"
            """#)
        defer { withExtendedLifetime(fake) {} }
        let output = try await CswapClient(executable: fake.executable).perform(.list)
        #expect(output.exitCode == 0)
        #expect(output.data == Data(FileManager.default.homeDirectoryForCurrentUser.path.utf8))
    }

    @Test func supportsHomeDirectorySymlink() async throws {
        let fake = try FakeCswap(script: "echo linked")
        defer { withExtendedLifetime(fake) {} }
        let bin = fake.directory.appending(path: ".local/bin")
        try FileManager.default.createDirectory(at: bin, withIntermediateDirectories: true)
        let link = bin.appending(component: "cswap")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: fake.executable)
        let location = try #require(CswapClient.resolve(home: fake.directory) {
            $0 == link && FileManager.default.isExecutableFile(atPath: $0.path)
        })
        let output = try await CswapClient(executable: location).perform(.list)
        #expect(output.data == Data("linked\n".utf8))
    }

    @Test func noFallbackToPathOrCurrentDirectory() async throws {
        let fake = try FakeCswap(script: #"touch "$0.started""#)
        for url in [fake.directory.appending(component: "missing"), URL(filePath: "cswap", relativeTo: fake.directory)] {
            await #expect(throws: CswapProcessError.notFound) {
                try await CswapClient(executable: url).perform(.list)
            }
        }
        #expect(!FileManager.default.fileExists(atPath: fake.executable.path + ".started"))
    }

    @Test(arguments: [CswapCommand.list, .preview])
    func readTimeoutReapsStalledChildEvenAfterEOF(_ command: CswapCommand) async throws {
        let fake = try FakeCswap(script: #"""
            echo $$ > "$0.pid"
            trap '' TERM
            echo "private@example.org"
            exec 1>&-
            exec /bin/sleep 5
            """#)
        // Leave time for a cold shell to record its PID when the full suite runs in parallel.
        // The deadline must still expire well before the child can exit on its own.
        let client = CswapClient(executable: fake.executable, timeout: 1.5)
        do {
            _ = try await client.perform(command)
            Issue.record("A stalled read must time out")
        } catch {
            #expect(error as? CswapProcessError == .timedOut)
            #expect(!error.localizedDescription.contains("private@example.org"))
        }
        let pidString = try String(contentsOf: fake.executable.appendingPathExtension("pid"), encoding: .utf8)
        let pid = try #require(Int32(pidString.trimmingCharacters(in: .whitespacesAndNewlines)))
        #expect(kill(pid, 0) == -1 && errno == ESRCH)
    }

    @Test func switchTimeoutReportsPendingOnceAndWaitsForExit() async throws {
        let fake = try FakeCswap(script: #"""
            /bin/sleep 0.4
            [ -f "$0.pending" ] && printf 'finished'
            """#)
        let client = CswapClient(executable: fake.executable, timeout: 0.1)
        try await confirmation("Pending before switch exits") { pending in
            let result = try await client.perform(.switchAccount(7)) {
                _ = FileManager.default.createFile(atPath: fake.executable.path + ".pending", contents: nil)
                pending()
            }
            #expect(result.data == Data("finished".utf8))
            #expect(result.exitCode == 0)
        }
    }

    @Test func outputLargerThanPipeCapacityIsDrained() async throws {
        let fake = try FakeCswap(script: "/bin/dd if=/dev/zero bs=65536 count=8")
        defer { withExtendedLifetime(fake) {} }
        let result = try await CswapClient(executable: fake.executable).perform(.list)
        #expect(result.data.count == 524_288)
        #expect(result.exitCode == 0)
    }

    @Test func oversizedOutputIsRejectedAfterDrainingToCompletion() async throws {
        let fake = try FakeCswap(script: #"""
            /bin/dd if=/dev/zero bs=1048576 count=9 && touch "$0.finished"
            """#)
        await #expect(throws: CswapProcessError.outputTooLarge) {
            try await CswapClient(executable: fake.executable).perform(.switchAccount(7))
        }
        #expect(FileManager.default.fileExists(atPath: fake.executable.path + ".finished"))
    }

    @Test func signalIsNeverReportedAsAPreviewExitCode() async throws {
        let fake = try FakeCswap(script: #"kill -INT $$"#)
        defer { withExtendedLifetime(fake) {} }
        await #expect(throws: CswapProcessError.readFailed) {
            try await CswapClient(executable: fake.executable).perform(.preview)
        }
    }

    @Test func pendingSwitchReturnsAfterChildExitEvenIfDescendantKeepsPipeOpen() async throws {
        let fake = try FakeCswap(script: #"""
            /bin/sleep 0.20
            /bin/sleep 20 &
            printf 'complete'
            """#)
        defer { withExtendedLifetime(fake) {} }
        let client = CswapClient(executable: fake.executable, timeout: 0.08)
        let start = ContinuousClock.now
        let result = try await client.perform(.switchAccount(7))
        #expect(result.data == Data("complete".utf8))
        // Before the descendant ends, with room for a slow Mac.
        #expect(ContinuousClock.now - start < .seconds(15))
    }

    @Test func pendingSwitchCannotWaitIndefinitelyForDescendantOutput() async throws {
        let fake = try FakeCswap(script: #"""
            /bin/sleep 0.20
            # Without a pause, which can be long on a busy Mac and would end the output.
            ( SECONDS=0; while [ "$SECONDS" -lt 5 ]; do printf ' '; done ) &
            printf 'complete'
            """#)
        defer { withExtendedLifetime(fake) {} }
        let client = CswapClient(executable: fake.executable, timeout: 0.08)
        await #expect(throws: CswapProcessError.readFailed) {
            try await client.perform(.switchAccount(7))
        }
    }

    @Test @MainActor func mainActorCanProgressWhileCswapRuns() async throws {
        let fake = try FakeCswap(script: #"""
            touch "$0.ready"
            while [ ! -f "$0.resume" ]; do /bin/sleep 0.01; done
            printf 'resumed'
            """#)
        let client = CswapClient(executable: fake.executable, timeout: 3)
        let task = Task { @MainActor in try await client.perform(.list) }
        let deadline = ContinuousClock.now + .seconds(2)
        while !FileManager.default.fileExists(atPath: fake.executable.path + ".ready"), .now < deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(FileManager.default.createFile(atPath: fake.executable.path + ".resume", contents: nil))
        let output = try await task.value
        #expect(output.data == Data("resumed".utf8))
    }
}
