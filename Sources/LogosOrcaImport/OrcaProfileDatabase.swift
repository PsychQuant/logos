import Foundation
import LogoSwitch
import SQLite3

/// Read-only access to an Orca profile database, also while Orca is running.
struct OrcaProfileDatabase {

    /// What tells one state of the database file from another.
    struct Fingerprint: Equatable {
        var size: Int
        var modified: Date
        var file: Int
    }

    static let supportedVersion = 3
    private static let attempts = 3

    var url: URL
    var fingerprint: (URL) -> Fingerprint? = Self.fingerprint(of:)

    init(url: URL, fingerprint: @escaping (URL) -> Fingerprint? = Self.fingerprint(of:)) {
        // SQLite follows links and keeps its log beside the real file, so that one is watched.
        self.url = URL(fileURLWithPath: RealPath.of(url.path))
        self.fingerprint = fingerprint
    }

    /// Runs `body` on a connection that sees one consistent state of the database.
    ///
    /// Orca removes its write-ahead log when it has nothing left to write. SQLite then
    /// refuses a plain read-only connection, because it would have to create that log, so
    /// the file is opened as immutable. That skips SQLite's locks, and the file is compared
    /// before and after instead.
    func read<Value>(_ body: (OrcaDatabaseConnection) throws -> Value) throws -> Value {
        for _ in 0..<Self.attempts {
            if hasLog {
                do {
                    return try open(immutable: false, body)
                } catch OrcaImportError.cannotRead(SQLITE_CANTOPEN) where !hasLog {
                    // Orca finished writing and removed the log in between.
                }
            }
            let before = fingerprint(url)
            let result = Result { try open(immutable: true, body) }
            // A database caught halfway through a write can also look damaged, so an error
            // counts only when the file held still.
            if let before, fingerprint(url) == before, !hasLog {
                return try result.get()
            }
        }
        throw OrcaImportError.changedWhileReading
    }

    private var hasLog: Bool {
        FileManager.default.fileExists(atPath: url.path + "-wal")
    }

    private func open<Value>(
        immutable: Bool, _ body: (OrcaDatabaseConnection) throws -> Value
    ) throws -> Value {
        let connection = try OrcaDatabaseConnection(url, immutable: immutable)
        try connection.execute("BEGIN")
        return try body(connection)
    }

    private static func fingerprint(of url: URL) -> Fingerprint? {
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: url.path),
              let size = attributes[.size] as? Int,
              let modified = attributes[.modificationDate] as? Date,
              let file = attributes[.systemFileNumber] as? Int
        else { return nil }
        return Fingerprint(size: size, modified: modified, file: file)
    }
}

/// The few SQLite calls an import needs. Error messages of SQLite are dropped on purpose:
/// they can quote the data that caused them.
final class OrcaDatabaseConnection {

    enum Column: Equatable {
        case null
        case integer(Int)
        case real(Double)
        case text(String)

        var text: String? {
            if case .text(let value) = self { value } else { nil }
        }
    }

    private var handle: OpaquePointer?

    init(_ url: URL, immutable: Bool) throws {
        let uri = url.absoluteString + (immutable ? "?mode=ro&immutable=1" : "?mode=ro")
        let status = sqlite3_open_v2(uri, &handle, SQLITE_OPEN_READONLY | SQLITE_OPEN_URI, nil)
        guard status == SQLITE_OK else {
            sqlite3_close(handle)
            handle = nil
            throw Self.error(status)
        }
        sqlite3_busy_timeout(handle, 1_000)
    }

    deinit { sqlite3_close(handle) }

    func execute(_ sql: String) throws {
        let status = sqlite3_exec(handle, sql, nil, nil, nil)
        guard status == SQLITE_OK else { throw Self.error(status) }
    }

    func rows(_ sql: String, _ arguments: [String] = []) throws -> [[Column]] {
        var statement: OpaquePointer?
        defer { sqlite3_finalize(statement) }
        var status = sqlite3_prepare_v2(handle, sql, -1, &statement, nil)
        guard status == SQLITE_OK else { throw Self.error(status) }

        let copies = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        for (index, argument) in arguments.enumerated() {
            sqlite3_bind_text(statement, Int32(index + 1), argument, -1, copies)
        }

        var rows: [[Column]] = []
        while true {
            status = sqlite3_step(statement)
            guard status == SQLITE_ROW else { break }
            rows.append((0..<sqlite3_column_count(statement)).map { column(statement, $0) })
        }
        guard status == SQLITE_DONE else { throw Self.error(status) }
        return rows
    }

    private func column(_ statement: OpaquePointer?, _ index: Int32) -> Column {
        switch sqlite3_column_type(statement, index) {
        case SQLITE_INTEGER: .integer(Int(sqlite3_column_int64(statement, index)))
        case SQLITE_FLOAT: .real(sqlite3_column_double(statement, index))
        case SQLITE_TEXT: .text(text(statement, index))
        default: .null
        }
    }

    /// All of it: a text can hold a NUL character, at which a C string would end.
    private func text(_ statement: OpaquePointer?, _ index: Int32) -> String {
        let start = sqlite3_column_text(statement, index)
        let count = Int(sqlite3_column_bytes(statement, index))
        return String(decoding: UnsafeBufferPointer(start: start, count: count), as: UTF8.self)
    }

    private static func error(_ status: Int32) -> OrcaImportError {
        switch status & 0xff {
        // A missing table or column, or JSON that is not JSON.
        case SQLITE_ERROR: .unexpectedStructure
        case SQLITE_NOTADB: .notADatabase
        default: .cannotRead(status & 0xff)
        }
    }
}
