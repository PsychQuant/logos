import Foundation
import Testing
@testable import LogosOrcaImport

@Suite("Orca locations")
struct OrcaLocationsTests {

    // spectra-scenario: orca-settings-import / Locating the sources of a profile / sources by active profile
    @Test("sources by active profile", arguments: [
        (index: nil, profile: "local-default", settingsFile: ".orca/settings.json"),
        (#"{"activeProfileId": "local-default"}"#, "local-default", ".orca/settings.json"),
        (#"{"activeProfileId": "work"}"#, "work",
         "Library/Application Support/orca/profiles/work/settings.json")
    ] as [(index: String?, profile: String, settingsFile: String)])
    func sources(_ row: (index: String?, profile: String, settingsFile: String)) throws {
        let fixture = try OrcaFixture()
        if let index = row.index { try fixture.writeIndex(index) }
        let database = fixture.orca.appending(path: "profiles/\(row.profile)/profile-state.db")
        try FileManager.default.createDirectory(
            at: database.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data().write(to: database)

        let locations = try OrcaLocations.find(home: fixture.home)
        #expect(locations.database.path == database.path)
        #expect(locations.settingsFile.path == fixture.home.appending(path: row.settingsFile).path)
    }

    // spectra-scenario: orca-settings-import / Profile name that leaves the profiles folder / parent folder in the profile name
    @Test("parent folder in the profile name")
    func parentFolder() throws {
        let fixture = try OrcaFixture()
        try fixture.writeIndex(#"{"activeProfileId": "../../other"}"#)
        #expect(throws: OrcaImportError.unreadableIndex) {
            try OrcaLocations.find(home: fixture.home)
        }
    }

    @Test("an index that is not what Orca writes", arguments: ["", "[]", #"{"activeProfileId": 3}"#, #"{"activeProfileId": ".."}"#])
    func malformedIndex(_ text: String) throws {
        let fixture = try OrcaFixture()
        try fixture.writeIndex(text)
        #expect(throws: OrcaImportError.unreadableIndex) {
            try OrcaLocations.find(home: fixture.home)
        }
    }

    @Test("no database means no Orca")
    func notInstalled() throws {
        let fixture = try OrcaFixture()
        #expect(throws: OrcaImportError.notFound) { try OrcaLocations.find(home: fixture.home) }
    }
}
