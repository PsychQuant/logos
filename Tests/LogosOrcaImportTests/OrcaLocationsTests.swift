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
         "Library/Application Support/orca/profiles/work/settings.json"),
        (#"{"activeProfileId": "Work Mac 工作"}"#, "Work Mac 工作",
         "Library/Application Support/orca/profiles/Work Mac 工作/settings.json")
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

    @Test("an index that is not what Orca writes", arguments: ["", "[]", #"{"activeProfileId": 3}"#, #"{"activeProfileId": ".."}"#,
        #"{"activeProfileId": "."}"#, #"{"activeProfileId": ""}"#, #"{"activeProfileId": "a/b"}"#
    ])
    func malformedIndex(_ text: String) throws {
        let fixture = try OrcaFixture()
        try fixture.writeIndex(text)
        #expect(throws: OrcaImportError.unreadableIndex) {
            try OrcaLocations.find(home: fixture.home)
        }
    }

    @Test("symbolic links to the settings are followed")
    func symbolicLinks() throws {
        let fixture = try OrcaFixture().write(settings: #"{"terminalFontSize": 12, "terminalLineHeight": 2}"#)
        let elsewhere = fixture.home.appending(path: "dotfiles.json")
        try Data(#"{"terminal.fontSize": 16}"#.utf8).write(to: elsewhere)
        let folder = fixture.home.appending(path: ".orca")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(
            at: folder.appending(path: "settings.json"), withDestinationURL: elsewhere)
        let settings = try fixture.read()
        #expect(settings.fontSize == 16)
        #expect(settings.lineHeight == 2)
    }

    @Test("no database means no Orca")
    func notInstalled() throws {
        let fixture = try OrcaFixture()
        #expect(throws: OrcaImportError.notFound) { try OrcaLocations.find(home: fixture.home) }
    }

    @Test("files of Orca are recognized under other names")
    func filesOfOrca() throws {
        let fixture = try OrcaFixture().write()
        let shared = fixture.home.appending(path: "dotfiles.json")
        try Data("{}".utf8).write(to: shared)
        try FileManager.default.createDirectory(
            at: fixture.home.appending(path: ".orca"), withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(
            at: fixture.home.appending(path: ".orca/settings.json"), withDestinationURL: shared)
        let link = fixture.home.appending(path: "terminal.json")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: fixture.database)

        for file in [shared, link, fixture.profile.appending(path: "new.json")] {
            #expect(OrcaSettings.isPartOfOrca(file, home: fixture.home), "\(file.lastPathComponent)")
        }
        #expect(!OrcaSettings.isPartOfOrca(fixture.home.appending(path: "other.json"), home: fixture.home))
    }
}
