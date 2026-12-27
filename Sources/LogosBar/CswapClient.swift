import Foundation

enum CswapCommand: Sendable, Equatable {
    case list
    case limitSettings
    case preview
    case switchAccount(Int)

    fileprivate var arguments: [String] {
        get throws {
            switch self {
            case .list: return ["list", "--json"]
            case .limitSettings: return ["config", "list", "--json"]
            case .preview: return ["auto", "--once", "--dry-run", "--json"]
            case .switchAccount(let number):
                guard number > 0 else { throw CswapProcessError.invalidTarget }
                return ["switch", String(number), "--json"]
            }
        }
    }
}

struct CswapOutput: Sendable {
    let data: Data
    let exitCode: Int32
}

// Never propagate process output, launch paths or Foundation errors to the UI.
enum CswapProcessError: Error, Equatable {
    case notFound, timedOut, invalidTarget, launchFailed, readFailed, outputTooLarge
}

struct CswapClient: Sendable {
    private let executable: URL?
    private let timeout: TimeInterval

    var executableURL: URL? {
        guard let executable, Self.canRun(executable) else { return nil }
        return executable
    }

    /// Background queries and the interactive CLI must address the same login.
    /// Never inherit Claude profile, endpoint, Python, or shell overrides.
    static var environment: [String: String] {
        let home = FileManager.default.homeDirectoryForCurrentUser
        return [
            "HOME": home.path, "USER": NSUserName(), "LANG": "en_US.UTF-8",
            "PATH": "/usr/bin:/bin:/usr/sbin:/sbin:\(home.path)/.local/bin:/opt/homebrew/bin:/usr/local/bin",
            "TMPDIR": FileManager.default.temporaryDirectory.path,
        ]
    }

    /// Resolve once for an entire operation, including the checks before and after a switch.
    init() {
        executable = Self.resolve(home: FileManager.default.homeDirectoryForCurrentUser)
        timeout = 30
    }

    init(executable: URL, timeout: TimeInterval = 30) {
        self.executable = executable
        self.timeout = timeout.isFinite && timeout > 0 ? min(timeout, 30) : 30
    }

    static func resolve(home: URL, isExecutable: (URL) -> Bool = canRun) -> URL? {
        [
            home.appending(path: ".local/bin/cswap"),
            URL(filePath: "/opt/homebrew/bin/cswap"),
            URL(filePath: "/usr/local/bin/cswap"),
        ].first(where: isExecutable)
    }

    private static func canRun(_ url: URL) -> Bool {
        guard url.isFileURL, url.baseURL == nil, url.path.hasPrefix("/") else { return false }
        let files = FileManager.default
        var directory: ObjCBool = false
        return files.fileExists(atPath: url.path, isDirectory: &directory)
            && !directory.boolValue && files.isExecutableFile(atPath: url.path)
    }

    func perform(
        _ command: CswapCommand,
        onPending: @escaping @Sendable () -> Void = {}
    ) async throws -> CswapOutput {
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                continuation.resume(with: Result { try launch(command, onPending: onPending) })
            }
        }
    }

    private func launch(_ command: CswapCommand, onPending: @Sendable () -> Void) throws -> CswapOutput {
        let arguments = try command.arguments
        guard let executable = executableURL else { throw CswapProcessError.notFound }
        let home = FileManager.default.homeDirectoryForCurrentUser
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        process.currentDirectoryURL = home
        process.environment = Self.environment
        process.standardInput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        let stdout = Pipe()
        process.standardOutput = stdout
        let exited = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in exited.signal() }
        do { try process.run() } catch { throw CswapProcessError.launchFailed }
        var deadline = DispatchTime.now() + timeout
        func handleTimeout() throws {
            if case .switchAccount = command {
                // A switch can already be changing the login. Never kill it or issue it twice.
                deadline = .distantFuture
                onPending()
                return
            }
            if process.isRunning {
                process.terminate()
                if exited.wait(timeout: .now() + 0.25) == .timedOut, process.isRunning {
                    kill(process.processIdentifier, SIGKILL)
                    _ = exited.wait(timeout: .now() + 1)
                }
            }
            throw CswapProcessError.timedOut
        }

        // Pipe EOF and child exit are independent. A descendant can keep the pipe
        // open, or the child can close stdout long before it exits.
        let handle = stdout.fileHandleForReading
        defer { try? handle.close() }
        var descriptor = pollfd(fd: handle.fileDescriptor, events: Int16(POLLIN), revents: 0)
        var buffer = [UInt8](repeating: 0, count: 64 * 1024)
        var data = Data()
        var failure: CswapProcessError?
        var drainDeadline: DispatchTime?
        let limit = 8 * 1024 * 1024
        while true {
            if !process.isRunning {
                // A descendant that keeps writing after cswap exits must not hold
                // a pending switch open indefinitely or supply an unbounded result.
                if drainDeadline == nil { drainDeadline = .now() + 0.25 }
                if let drainDeadline, DispatchTime.now() >= drainDeadline {
                    failure = .readFailed
                    break
                }
            } else if DispatchTime.now() >= deadline {
                try handleTimeout()
            }
            let ready = poll(&descriptor, 1, 50)
            if ready == 0 {
                if drainDeadline != nil { break }
                continue
            }
            let count = ready < 0 ? -1 : read(descriptor.fd, &buffer, buffer.count)
            if count < 0 {
                if errno == EINTR { continue }
                failure = .readFailed
                break
            }
            if count == 0 { break }
            // Bound storage but keep draining so a large response never blocks a switch.
            if data.count + count > limit { failure = .outputTooLarge }
            if failure == nil { data.append(buffer, count: count) }
        }
        if exited.wait(timeout: deadline) == .timedOut {
            try handleTimeout()
            exited.wait()
        }
        if let failure { throw failure }
        guard process.terminationReason == .exit else { throw CswapProcessError.readFailed }
        return CswapOutput(data: data, exitCode: process.terminationStatus)
    }
}
