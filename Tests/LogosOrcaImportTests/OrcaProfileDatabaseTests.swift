import Foundation
import Testing
@testable import LogosOrcaImport

@Suite("Orca profile database")
struct OrcaProfileDatabaseTests {

    // spectra-scenario: orca-settings-import / Reading a database at rest / folder is byte-identical afterwards
    @Test("folder is byte-identical afterwards")
    func readingLeavesNoTrace() throws {
        let fixture = try OrcaFixture().write(settings: #"{"terminalFontSize": 12}"#)
        let before = try fixture.snapshot()
        #expect(try fixture.read().fontSize == 12)
        #expect(try fixture.snapshot() == before)
    }

    // spectra-scenario: orca-settings-import / Reading while a writer is connected / value that is only in the log
    @Test("value that is only in the log")
    func valueInTheLog() throws {
        let fixture = try OrcaFixture().write(settings: #"{"terminalFontSize": 12}"#)
        let writer = try OrcaFixture.Writer(fixture.database)
        try writer.set("settings", #"{"terminalFontSize": 17}"#)
        let database = try Data(contentsOf: fixture.database)

        #expect(try fixture.read().fontSize == 17)
        #expect(try Data(contentsOf: fixture.database) == database)
        // The writer still works, so the read took no lock that outlives it.
        try writer.set("settings", #"{"terminalFontSize": 18}"#)
        #expect(try fixture.read().fontSize == 18)
        writer.close()
    }

    // spectra-scenario: orca-settings-import / Orca writes during a read / a write in the middle of a read
    @Test("a write in the middle of a read")
    func writeDuringARead() throws {
        let fixture = try OrcaFixture().write(settings: "{}")
        let writer = try OrcaFixture.Writer(fixture.database)
        try writer.set("settings", #"{"terminalFontSize": 12}"#)

        let sizes = try OrcaProfileDatabase(url: fixture.database).read { connection in
            let first = try OrcaStoredSettings(connection).values["terminalFontSize"]
            // Fails at once if the read holds a lock that keeps a writer out.
            try writer.set("settings", #"{"terminalFontSize": 17}"#)
            return [first, try OrcaStoredSettings(connection).values["terminalFontSize"]]
        }
        #expect(sizes == [.number(12), .number(12)])
        #expect(try fixture.read().fontSize == 17)
        writer.close()
    }

    /// What Orca leaves behind when it is killed. The last connection to a database normally
    /// writes the log back and removes it, which an import must not do.
    @Test("a log without a writer is read and left in place")
    func abandonedLog() throws {
        let fixture = try OrcaFixture().write(settings: #"{"terminalFontSize": 12}"#)
        let writer = try OrcaFixture.Writer(fixture.database)
        try writer.set("settings", #"{"terminalFontSize": 17}"#)
        let copy = try OrcaFixture()
        for suffix in ["", "-wal"] {
            try FileManager.default.copyItem(
                atPath: fixture.database.path + suffix, toPath: copy.database.path + suffix)
        }
        writer.close()

        // The folder itself gets a new date from the shared-memory index beside the log.
        let isData = { (name: String) in name.hasSuffix(".db") || name.hasSuffix("-wal") }
        let before = try copy.snapshot().filter { isData($0.key) }
        #expect(before.count == 2)
        #expect(try copy.read().fontSize == 17)
        #expect(try copy.snapshot().filter { isData($0.key) } == before)
    }

    // spectra-scenario: orca-settings-import / Database that keeps changing / three changed reads in a row
    @Test("three changed reads in a row")
    func keepsChanging() throws {
        let fixture = try OrcaFixture().write()
        var time = 0.0
        let database = OrcaProfileDatabase(url: fixture.database) { _ in
            time += 1
            return .init(size: 1, modified: Date(timeIntervalSince1970: time), file: 1)
        }
        var reads = 0
        #expect(throws: OrcaImportError.changedWhileReading) {
            try database.read { _ in reads += 1 }
        }
        #expect(reads == 3)
    }

    @Test("a read that is unchanged the second time is used")
    func settlesDown() throws {
        let fixture = try OrcaFixture().write()
        var times = [1.0, 2.0, 3.0, 3.0]
        let database = OrcaProfileDatabase(url: fixture.database) { _ in
            .init(size: 1, modified: Date(timeIntervalSince1970: times.removeFirst()), file: 1)
        }
        var reads = 0
        let result = try database.read { _ in
            reads += 1
            return reads
        }
        #expect(result == 2)
    }

    @Test("a linked database is watched where it really is")
    func linkedDatabase() throws {
        let fixture = try OrcaFixture().write()
        let real = fixture.home.appending(path: "moved.db")
        try FileManager.default.moveItem(at: fixture.database, to: real)
        try FileManager.default.createSymbolicLink(at: fixture.database, withDestinationURL: real)
        #expect(throws: OrcaImportError.changedWhileReading) {
            try OrcaProfileDatabase(url: fixture.database).read { _ in
                try Data(contentsOf: real).write(to: real, options: .atomic)
            }
        }
    }

    // spectra-scenario: orca-settings-import / Format differs from the known one / refused databases
    @Test("refused databases")
    func refusedDatabases() throws {
        let newer = try OrcaFixture().write(version: 4)
        #expect(throws: OrcaImportError.unsupportedVersion(4)) { try newer.read() }

        let noTable = try OrcaFixture().write(schema: "CREATE TABLE other (x);")
        #expect(throws: OrcaImportError.unexpectedStructure) { try noTable.read() }

        let list = try OrcaFixture().write(settings: "[1]")
        #expect(throws: OrcaImportError.unexpectedStructure) { try list.read() }

        let twice = try OrcaFixture().write(schema: """
            CREATE TABLE profile_state_documents (domain TEXT, payload TEXT);
            INSERT INTO profile_state_documents VALUES ('settings', '{}'), ('settings', '{}');
            """)
        #expect(throws: OrcaImportError.unexpectedStructure) { try twice.read() }

        let text = try OrcaFixture()
        try Data(String(repeating: "not a database ", count: 100).utf8).write(to: text.database)
        #expect(throws: OrcaImportError.notADatabase) { try text.read() }
    }

    // spectra-scenario: orca-settings-import / Format differs from the known one / refused databases
    @Test("a projects document without a value is refused")
    func emptyProjects() throws {
        let fixture = try OrcaFixture().write(schema: """
            CREATE TABLE profile_state_documents (domain TEXT, payload TEXT);
            INSERT INTO profile_state_documents VALUES ('settings', '{}'), ('repos', NULL);
            """)
        #expect(throws: OrcaImportError.unexpectedStructure) { try fixture.read() }
    }

    @Test("other shapes that are refused", arguments: [
        ("{broken", "[]"), ("{}", #"{"path": "/work"}"#)
    ])
    func moreRefusedShapes(settings: String, projects: String) throws {
        let fixture = try OrcaFixture().write(settings: settings, projects: projects)
        #expect(throws: OrcaImportError.unexpectedStructure) { try fixture.read() }
    }

    @Test("a table without the expected column is refused")
    func missingColumn() throws {
        let fixture = try OrcaFixture().write(
            schema: "CREATE TABLE profile_state_documents (domain TEXT, body TEXT);")
        #expect(throws: OrcaImportError.unexpectedStructure) { try fixture.read() }
    }
}
