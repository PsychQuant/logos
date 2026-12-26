import Foundation
import SQLite3
@testable import LogosOrcaImport

/// An Orca installation made up for a test, in a home folder of its own.
final class OrcaFixture {

    let home: URL
    var orca: URL { home.appending(path: "Library/Application Support/orca") }
    var profile: URL { orca.appending(path: "profiles/local-default") }
    var database: URL { profile.appending(path: "profile-state.db") }

    init() throws {
        home = FileManager.default.temporaryDirectory
            .appending(path: "logos-orca-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: profile, withIntermediateDirectories: true)
    }

    deinit { try? FileManager.default.removeItem(at: home) }

    static let schema = """
        CREATE TABLE profile_state_documents (
          domain TEXT PRIMARY KEY NOT NULL, payload TEXT NOT NULL,
          domain_version INTEGER NOT NULL, revision INTEGER NOT NULL,
          updated_at INTEGER NOT NULL, content_hash TEXT NOT NULL);
        """

    /// A database at rest, in write-ahead-log mode like Orca's own.
    @discardableResult
    func write(
        settings: String = "{}", projects: String = "[]", version: Int = 3,
        schema: String = OrcaFixture.schema
    ) throws -> OrcaFixture {
        let writer = try Writer(database)
        try writer.run("PRAGMA journal_mode=WAL; PRAGMA user_version=\(version);")
        try writer.run(schema)
        if schema == OrcaFixture.schema {
            try writer.set("settings", settings)
            try writer.set("repos", projects)
        }
        try writer.run("PRAGMA wal_checkpoint(TRUNCATE);")
        writer.close()
        for suffix in ["-wal", "-shm"] {
            try? FileManager.default.removeItem(atPath: database.path + suffix)
        }
        return self
    }

    func writeSettingsFile(_ text: String) throws {
        let file = home.appending(path: ".orca/settings.json")
        try FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: file)
    }

    func writeIndex(_ text: String) throws {
        try Data(text.utf8).write(to: orca.appending(path: "orca-profile-index.json"))
    }

    func read() throws -> OrcaSettings {
        try OrcaSettings.read(home: home)
    }

    /// Every file below the home folder with its contents and modification time.
    func snapshot() throws -> [String: String] {
        let files = FileManager.default.enumerator(atPath: home.path)?.allObjects as? [String] ?? []
        return try files.reduce(into: [:]) { result, name in
            let path = home.appending(path: name).path
            let attributes = try FileManager.default.attributesOfItem(atPath: path)
            let contents = FileManager.default.contents(atPath: path)?.base64EncodedString() ?? ""
            let modified = (attributes[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0
            result[name] = "\(modified) \(contents)"
        }
    }

    final class Writer {
        private var handle: OpaquePointer?

        init(_ url: URL) throws {
            guard sqlite3_open(url.path, &handle) == SQLITE_OK else { throw Failure() }
        }

        func run(_ sql: String) throws {
            guard sqlite3_exec(handle, sql, nil, nil, nil) == SQLITE_OK else { throw Failure() }
        }

        func set(_ domain: String, _ payload: String) throws {
            let quoted = payload.replacing("'", with: "''")
            try run("""
                INSERT INTO profile_state_documents VALUES ('\(domain)', '\(quoted)', 1, 1, 1, '')
                ON CONFLICT(domain) DO UPDATE SET payload = excluded.payload;
                """)
        }

        func close() {
            sqlite3_close(handle)
            handle = nil
        }

        deinit { close() }
    }

    struct Failure: Error {}
}

/// The same numbers in every run.
struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) { state = seed }

    mutating func next() -> UInt64 {
        state &+= 0x9e37_79b9_7f4a_7c15
        var z = state
        z = (z ^ (z >> 30)) &* 0xbf58_476d_1ce4_e5b9
        z = (z ^ (z >> 27)) &* 0x94d0_49bb_1331_11eb
        return z ^ (z >> 31)
    }
}
