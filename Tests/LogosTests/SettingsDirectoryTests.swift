import Foundation
import LogoSwitch
import Testing
@testable import Logos

@Suite("Settings folder at launch")
struct SettingsDirectoryTests {

    // spectra-scenario: lifecycle-observability / A settings folder at launch / the argument decides the folder
    @Test("the argument decides the folder", arguments: [
        ([], false),
        (["--settings-directory", "/tmp/x"], true),
        (["--settings-directory"], false),
        (["--settings-directory", "relative"], false),
        (["--settings-directory", "--workspace", "/w"], false),
        (["--workspace", "/w", "--settings-directory", "/tmp/x"], true)
    ] as [([String], Bool)])
    @MainActor func folder(arguments: [String], isRequested: Bool) throws {
        #expect(SettingsDirectory.directory(for: ["Logos"] + arguments, isHostingTests: false)
            == (isRequested ? "/tmp/x" : nil))
        #expect(SettingsDirectory.persistence(in: nil).directory == SettingsPersistence().directory)

        // The same with folders of this test, to see where the settings come from and go to.
        let root = NSTemporaryDirectory() + "logos-settings-\(UUID().uuidString)"
        defer { try? FileManager.default.removeItem(atPath: root) }
        let standard = SettingsPersistence(directory: root + "/standard")
        let requested = SettingsPersistence(directory: root + "/requested")
        try ProjectList(persistence: standard).add([Project(path: "/work/standard", name: "")])
        try ProjectList(persistence: requested).add([Project(path: "/work/requested", name: "")])
        let list = ProjectList(persistence: SettingsDirectory.persistence(
            in: SettingsDirectory.directory(
                for: arguments.map { $0 == "/tmp/x" ? requested.directory : $0 }, isHostingTests: false),
            standard: standard))
        #expect(list.projects.map(\.name) == [isRequested ? "requested" : "standard"])
        try list.add([Project(path: "/work/added", name: "")])
        #expect(ProjectList(persistence: standard).projects.count == (isRequested ? 1 : 2))
        #expect(ProjectList(persistence: requested).projects.count == (isRequested ? 2 : 1))
    }

    @Test("a UI test and an app that hosts tests have a folder of their own")
    func testing() {
        for (arguments, isHosting) in [(["Logos", "--ui-testing"], false), (["Logos"], true)] {
            let directory = SettingsDirectory.directory(for: arguments, isHostingTests: isHosting)
            #expect(directory?.hasPrefix(NSTemporaryDirectory()) == true)
        }
    }
}
