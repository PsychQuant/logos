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
        let base = NSTemporaryDirectory() + "logos-open-\(UUID().uuidString)"
        defer { try? FileManager.default.removeItem(atPath: base) }
        let list = ProjectList(persistence: makePersistence())
        for name in ["Alpha", "Beta"] {
            try FileManager.default.createDirectory(
                atPath: "\(base)/\(name)", withIntermediateDirectories: true)
            try list.add([Project(path: "\(base)/\(name)", name: name)])
        }
        func makeWorkspace() -> WorkspaceModel {
            WorkspaceModel(persistence: WorkspacePersistence(defaults: tracker.make(prefix: "logos.projects")))
        }
        let workspace = makeWorkspace()
        await workspace.openWorkspaceAsync(at: "\(base)/Alpha")

        // The menu as the File menu shows it, and the action of its second item.
        _ = NSApplication.shared
        let menu = NSHostingMenu(rootView: OpenProjectMenu(projectList: list, workspace: workspace))
        menu.update()
        let items = try #require(menu.items.first?.submenu)
        items.update()
        #expect(items.items.prefix(2).map(\.title) == ["Alpha", "Beta"])
        items.performActionForItem(at: 1)
        for _ in 0..<100 where workspace.rootNode?.path != list.projects[1].path {
            try await Task.sleep(for: .milliseconds(20))
        }

        let viaOpenWorkspace = makeWorkspace()
        await viaOpenWorkspace.openWorkspaceAsync(at: "\(base)/Beta")
        #expect(workspace.rootNode?.path == list.projects[1].path)
        #expect(workspace.rootNode?.path == viaOpenWorkspace.rootNode?.path)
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
