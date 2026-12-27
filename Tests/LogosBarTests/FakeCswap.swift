import Foundation

/// Test-only executable, completely separate from the user's cswap and login state.
final class FakeCswap: Sendable {
    let directory: URL
    let executable: URL

    init(script: String) throws {
        let files = FileManager.default
        directory = files.temporaryDirectory.appending(component: "Logos Switch \(UUID().uuidString)")
        executable = directory.appending(component: "cswap")
        try files.createDirectory(at: directory, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        try ("#!/bin/sh\n" + script + "\n").write(to: executable, atomically: true, encoding: .utf8)
        try files.setAttributes([.posixPermissions: 0o700], ofItemAtPath: executable.path)
    }

    deinit {
        try? FileManager.default.removeItem(at: directory)
    }
}
