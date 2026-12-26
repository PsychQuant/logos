import Foundation
import Testing
@testable import Logos

@Suite("Project list")
@MainActor
struct ProjectListTests {

    // spectra-scenario: project-list / Adding projects to an existing list / one known and one new folder
    @Test("one known and one new folder")
    func addingKeepsKnownFolders() {
        let persistence = makePersistence()
        let list = ProjectList(persistence: persistence)
        list.add([Project(path: "/work/alpha", name: "Alpha")])
        list.add([
            Project(path: "/work/alpha/", name: "Renamed"),
            Project(path: "/work/beta", name: "Beta")
        ])

        let expected = [
            Project(path: "/work/alpha", name: "Alpha"),
            Project(path: "/work/beta", name: "Beta")
        ]
        #expect(list.projects == expected)
        #expect(ProjectList(persistence: persistence).projects == expected)
    }

    @Test("the same folder twice in one addition is added once")
    func duplicatesInOneAddition() {
        let list = ProjectList(persistence: makePersistence())
        list.add([
            Project(path: "/work/x/../alpha", name: "First"),
            Project(path: "/work/alpha", name: "Second")
        ])
        #expect(list.projects == [Project(path: "/work/alpha", name: "First")])
    }

    @Test("a project without a name is named after its folder")
    func nameFallsBackToTheFolder() {
        #expect(Project(path: "/work/alpha", name: "  ").name == "alpha")
    }

    @Test("a removed project is gone after a reload")
    func removing() {
        let persistence = makePersistence()
        let list = ProjectList(persistence: persistence)
        list.add([Project(path: "/work/a", name: ""), Project(path: "/work/b", name: "")])
        list.remove(path: "/work/a")
        #expect(ProjectList(persistence: persistence).projects.map(\.path) == ["/work/b"])
    }

    private func makePersistence() -> SettingsPersistence {
        SettingsPersistence(directory: NSTemporaryDirectory() + "logos-projects-\(UUID().uuidString)")
    }
}
