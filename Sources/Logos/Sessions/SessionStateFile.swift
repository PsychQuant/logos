import Foundation
import os

/// `sessions.json`: the projects, tabs and panes of every account (#152).
struct SessionStateFile {

    struct Loaded: Equatable {
        /// By account id.
        var accounts: [String: AccountSessions]
        /// The account of the window used last.
        var frontAccount: String?
        /// There was no file, so Logos has not saved sessions before.
        var isFirstLaunch = false
        /// The new name of a file that could not be used.
        var keptFile: String?
    }

    private struct Content: Codable {
        let version: Int
        let accounts: [String: AccountSessions]
        let frontAccount: String?
    }

    private struct Header: Decodable { let version: Int }

    private static let filename = "sessions.json"
    private static let version = 1

    let persistence: SettingsPersistence

    func load() -> Loaded {
        do {
            guard let header: Header = try persistence.load(from: Self.filename) else {
                return Loaded(accounts: [:], isFirstLaunch: true)
            }
            if header.version == Self.version,
               let content: Content = try persistence.load(from: Self.filename) {
                let panes = content.accounts.values.flatMap(\.panes).map(\.id)
                // Two places for one pane would share one terminal.
                guard Set(panes).count == panes.count else { throw CocoaError(.coderInvalidValue) }
                return Loaded(accounts: content.accounts, frontAccount: content.frontAccount)
            }
            Log.session.error("saved sessions have version \(header.version, privacy: .public)")
        } catch {
            Log.session.error("saved sessions could not be read")
        }
        return Loaded(accounts: [:], keptFile: setAside())
    }

    func save(_ accounts: [String: AccountSessions], frontAccount: String?) throws {
        try persistence.save(
            Content(version: Self.version, accounts: accounts, frontAccount: frontAccount),
            to: Self.filename, isReplacing: true)
    }

    /// Moves the file away, because the next save would replace it.
    private func setAside() -> String {
        let name = "sessions-\(UUID().uuidString.prefix(8)).json"
        do {
            try FileManager.default.moveItem(
                atPath: "\(persistence.directory)/\(Self.filename)",
                toPath: "\(persistence.directory)/\(name)")
            return name
        } catch {
            // What cannot be moved cannot be replaced either.
            Log.session.error("saved sessions could not be set aside")
            return Self.filename
        }
    }
}
