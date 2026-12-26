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

    // spectra-scenario: orca-settings-import / Format differs from the known one / refused databases
    @Test("refused databases")
    func refusedDatabases() throws {
        let newer = try OrcaFixture().write(version: 4)
        #expect(throws: OrcaImportError.unsupportedVersion(4)) { try newer.read() }

        let noTable = try OrcaFixture().write(schema: "CREATE TABLE other (x);")
        #expect(throws: OrcaImportError.unexpectedStructure) { try noTable.read() }

        let list = try OrcaFixture().write(settings: "[1]")
        #expect(throws: OrcaImportError.unexpectedStructure) { try list.read() }

        let text = try OrcaFixture()
        try Data(String(repeating: "not a database ", count: 100).utf8).write(to: text.database)
        #expect(throws: OrcaImportError.notADatabase) { try text.read() }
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
