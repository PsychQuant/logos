import AppKit
import Foundation
import SwiftUI
import Testing
@testable import Logos

@Suite("Project list")
@MainActor
final class ProjectListTests {

    private let tracker = IsolatedDefaultsTracker()
    deinit { tracker.teardown() }

    // spectra-scenario: project-list / Adding projects to an existing list / one known and one new folder
    @Test("one known and one new folder")
    func addingKeepsKnownFolders() throws {
        let persistence = makePersistence()
        let list = ProjectList(persistence: persistence)
        try list.add([Project(path: "/work/alpha", name: "Alpha")])
        try list.add([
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

    // spectra-scenario: project-list / A folder listed twice in the file / duplicate in the file
    @Test("duplicate in the file")
    func duplicateInTheFile() throws {
        let persistence = makePersistence()
        try persistence.save([
            ["path": "/work/alpha", "name": "First"], ["path": "/work/beta", "name": "Beta"],
            ["path": "/work/alpha/", "name": "Second"]
        ], to: "projects.json")
        #expect(ProjectList(persistence: persistence).projects == [
            Project(path: "/work/alpha", name: "First"), Project(path: "/work/beta", name: "Beta")
        ])
    }

    // spectra-scenario: project-list / A folder listed twice in the file / one folder under three names
    @Test("one folder under three names")
    func otherSpellings() throws {
        let base = NSTemporaryDirectory() + "logos-alias-\(UUID().uuidString)"
        defer { try? FileManager.default.removeItem(atPath: base) }
        try FileManager.default.createDirectory(atPath: "\(base)/Alpha", withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(atPath: "\(base)/link", withDestinationPath: "\(base)/Alpha")
        // Only a volume that ignores case knows the folder by this name too.
        let ignoresCase = FileManager.default.fileExists(atPath: "\(base)/ALPHA")
        let persistence = makePersistence()
        try persistence.save(
            ["Alpha", "link", "ALPHA"].map { ["path": "\(base)/\($0)", "name": $0] }, to: "projects.json")
        #expect(ProjectList(persistence: persistence).projects.map(\.name)
            == (ignoresCase ? ["Alpha"] : ["Alpha", "ALPHA"]))
    }

    // spectra-scenario: project-list / Path with a parent folder / parent of a linked folder
    @Test("parent of a linked folder")
    func parentOfALink() throws {
        let base = NSTemporaryDirectory() + "logos-parent-\(UUID().uuidString)"
        defer { try? FileManager.default.removeItem(atPath: base) }
        for folder in ["archive/team", "archive/repo"] {
            try FileManager.default.createDirectory(
                atPath: "\(base)/\(folder)", withIntermediateDirectories: true)
        }
        try FileManager.default.createSymbolicLink(
            atPath: "\(base)/link", withDestinationPath: "\(base)/archive/team")
        #expect(Project(path: "\(base)/link/../repo", name: "").path.hasSuffix("/archive/repo"))
        #expect(Project(path: "/work/a/../b/", name: "").path == "/work/b")
    }

    @Test("a saved list is replaced as a whole, also behind a link")
    func replacedFile() throws {
        let persistence = makePersistence()
        let elsewhere = persistence.directory + "-elsewhere.json"
        try FileManager.default.createDirectory(
            atPath: persistence.directory, withIntermediateDirectories: true)
        try "[]".write(toFile: elsewhere, atomically: true, encoding: .utf8)
        let file = persistence.directory + "/projects.json"
        try FileManager.default.createSymbolicLink(atPath: file, withDestinationPath: elsewhere)
        let number = { try FileManager.default.attributesOfItem(atPath: elsewhere)[.systemFileNumber] as? Int }
        let before = try number()
        try ProjectList(persistence: persistence).add([Project(path: "/work/a", name: "A")])
        #expect(try number() != before)
        #expect(try FileManager.default.destinationOfSymbolicLink(atPath: file) == elsewhere)
        #expect(ProjectList(persistence: persistence).projects.map(\.name) == ["A"])
    }

    // spectra-scenario: project-list / The list cannot be saved / file that cannot be written
    @Test("file that cannot be written")
    func failedSave() throws {
        let persistence = makePersistence()
        let list = ProjectList(persistence: persistence)
        try list.add([Project(path: "/work/alpha", name: "")])
        let file = "\(persistence.directory)/projects.json"
        try FileManager.default.removeItem(atPath: file)
        try FileManager.default.createDirectory(atPath: file, withIntermediateDirectories: true)

        #expect(throws: (any Error).self) { try list.add([Project(path: "/work/beta", name: "")]) }
        #expect(throws: (any Error).self) { try list.remove(path: "/work/alpha") }
        #expect(list.projects.map(\.path) == ["/work/alpha"])
    }

    // spectra-scenario: project-list / Opening a project from the menu / the second of two projects
    @Test("the second of two projects")
    func opening() async throws {
        let bench = SessionBench()
        defer { bench.remove() }
        let account = try bench.account("a"), store = bench.store!
        let alpha = try bench.folder("alpha"), beta = try bench.folder("beta")
        try bench.projects.add([Project(path: alpha, name: "Alpha"), Project(path: beta, name: "Beta")])
        store.openProject(at: alpha, in: account)
        let before = store.workspace(of: alpha, in: account)
        await before.load()
        #expect(before.files.rootNode?.path == alpha)

        // The menu as the File menu shows it, and the action of its second item.
        _ = NSApplication.shared
        let menu = NSHostingMenu(rootView: OpenProjectMenu(store: store, canOpen: true) {
            store.openPicked($0.path, in: account)
        })
        menu.update()
        let items = try #require(menu.items.first?.submenu)
        items.update()
        #expect(items.items.prefix(2).map(\.title) == ["Alpha", "Beta"])
        items.performActionForItem(at: 1)

        let project = try #require(store.sessions(of: account).activeProject)
        #expect(project.path == beta)
        #expect(project.tabs.count == 1)
        let workspace = store.workspace(of: project.path, in: account)
        await workspace.load()
        #expect(workspace.files.rootNode?.path == beta)
    }

    @Test("without an account, a project can be removed but not opened")
    func menuWithoutAccount() throws {
        let bench = SessionBench()
        defer { bench.remove() }
        try bench.projects.add([Project(path: "/work/alpha", name: "")])
        _ = NSApplication.shared
        let menu = NSHostingMenu(rootView: OpenProjectMenu(store: bench.store, canOpen: false) { _ in })
        menu.update()
        let items = try #require(menu.items.first?.submenu)
        items.update()
        #expect(items.items[0].title == "alpha" && !items.items[0].isEnabled)
        let removal = try #require(items.items.last)
        #expect(removal.title == "Remove from List" && removal.isEnabled)
        removal.submenu?.update()
        #expect(removal.submenu?.items.map(\.isEnabled) == [true])
    }

    @Test("the same folder twice in one addition is added once")
    func duplicatesInOneAddition() throws {
        let list = ProjectList(persistence: makePersistence())
        try list.add([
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
    func removing() throws {
        let persistence = makePersistence()
        let list = ProjectList(persistence: persistence)
        try list.add([Project(path: "/work/a", name: ""), Project(path: "/work/b", name: "")])
        try list.remove(path: "/work/a")
        #expect(ProjectList(persistence: persistence).projects.map(\.path) == ["/work/b"])
    }

    private func makePersistence() -> SettingsPersistence {
        SettingsPersistence(directory: NSTemporaryDirectory() + "logos-projects-\(UUID().uuidString)")
    }
}
