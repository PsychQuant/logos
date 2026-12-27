import Foundation
import LogoSwitch
import Testing
@testable import Logos

@Suite("Settings folder at launch")
struct SettingsDirectoryTests {

    // spectra-scenario: lifecycle-observability / A settings folder at launch / the argument decides the folder
    @Test("the argument decides the folder", arguments: [
        ([], nil),
        (["--settings-directory", "/tmp/x"], "/tmp/x"),
        (["--settings-directory"], nil),
        (["--settings-directory", "relative"], nil),
        (["--settings-directory", "--workspace", "/w"], nil),
        (["--workspace", "/w", "--settings-directory", "/tmp/x"], "/tmp/x")
    ] as [([String], String?)])
    func folder(arguments: [String], expected: String?) {
        let directory = SettingsDirectory.directory(for: ["Logos"] + arguments, isHostingTests: false)
        #expect(directory == expected)
        #expect(SettingsDirectory.persistence(in: directory).directory
            == expected ?? SettingsPersistence().directory)
    }

    @Test("the settings are saved in the requested folder")
    @MainActor func saving() throws {
        let folder = NSTemporaryDirectory() + "logos-requested-\(UUID().uuidString)"
        defer { try? FileManager.default.removeItem(atPath: folder) }
        let persistence = SettingsDirectory.persistence(in: SettingsDirectory.directory(
            for: ["Logos", "--settings-directory", folder], isHostingTests: false))
        try ProjectList(persistence: persistence).add([Project(path: "/work/alpha", name: "")])
        #expect(FileManager.default.fileExists(atPath: folder + "/projects.json"))
    }

    @Test("a UI test and an app that hosts tests have a folder of their own")
    func testing() {
        for (arguments, isHosting) in [(["Logos", "--ui-testing"], false), (["Logos"], true)] {
            let directory = SettingsDirectory.directory(for: arguments, isHostingTests: isHosting)
            #expect(directory?.hasPrefix(NSTemporaryDirectory()) == true)
        }
    }
}
