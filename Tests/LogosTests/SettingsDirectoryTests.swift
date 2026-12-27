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
        #expect(SettingsDirectory.requested(by: ["Logos"] + arguments) == expected)
    }
}
