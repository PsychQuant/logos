import Foundation
import Testing
@testable import Logos

@Suite("Saved sessions")
struct SessionStateFileTests {

    private let directory = NSTemporaryDirectory() + "logos-sessions-\(UUID().uuidString)"
    private var file: SessionStateFile {
        SessionStateFile(persistence: SettingsPersistence(directory: directory))
    }
    private static let project = #"{"path": "/work", "checkouts": [{"path": "/work", "tabs": [], "closedTabs": []}]}"#
    private var path: String { "\(directory)/sessions.json" }

    private func write(_ text: String) throws {
        try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
        try Data(text.utf8).write(to: URL(fileURLWithPath: path))
    }

    private func otherFiles() throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: directory).filter { $0 != "sessions.json" }
    }

    // spectra-scenario: session-restore / Relaunch / an arrangement read back
    @Test("an arrangement read back")
    func roundTrip() throws {
        defer { try? FileManager.default.removeItem(atPath: directory) }
        var sessions = AccountSessions()
        sessions.open("/work/alpha")
        let first = sessions.addTab(in: "/work/alpha")
        sessions.rename(tab: first, to: "Docs")
        sessions.split(.right)
        let border = try #require(sessions.activeTab?.layout.borders().first)
        sessions.moveBorder(border.id, to: 0.3)
        let pane = try #require(sessions.activePane?.id)
        sessions.update(pane: pane) { $0.conversation = UUID().uuidString.lowercased(); $0.isUsed = true }
        sessions.addTab(in: "/work/alpha")
        sessions.open("/work/beta")
        sessions.open("/work/alpha")

        try file.save(["account": sessions], frontAccount: "account")
        #expect(file.load() == .init(accounts: ["account": sessions], frontAccount: "account"))
    }

    // spectra-scenario: session-restore / A file that cannot be used / files that are kept
    @Test("files that are kept", arguments: [
        #"{"version": 1, "acc"#, #"{"version": 99, "accounts": {}}"#,
        #"{"version": 1, "accounts": {"a": {"projects": [], "activeProjectPath": "/gone"}}}"#,
        #"{"version": 1, "accounts": {"a": {"projects": [\#(project), \#(project)], "activeProjectPath": "/work"}}}"#, nil
    ])
    func unusableFiles(content: String?) throws {
        defer { try? FileManager.default.removeItem(atPath: directory) }
        guard let content else {
            #expect(file.load() == .init(accounts: [:], isFirstLaunch: true))
            return #expect(!FileManager.default.fileExists(atPath: directory))
        }
        try write(content)
        let loaded = file.load()
        #expect(loaded.accounts.isEmpty)
        let kept = try #require(loaded.keptFile)
        #expect(try otherFiles() == [kept])
        #expect(try String(contentsOfFile: "\(directory)/\(kept)", encoding: .utf8) == content)
        #expect(!loaded.isFirstLaunch)
        #expect(!FileManager.default.fileExists(atPath: path))
    }

    @Test("the project that the damaged file has twice is one that can be read")
    func readableProject() throws {
        defer { try? FileManager.default.removeItem(atPath: directory) }
        try write(#"{"version": 1, "accounts": {"a": {"projects": [\#(Self.project)], "activeProjectPath": "/work"}}}"#)
        #expect(file.load().accounts["a"]?.projects.map(\.path) == ["/work"])
    }

    // spectra-scenario: session-restore / A file that cannot be used / files that are kept
    @Test("a file in which another pane than the active one fills the tab is not used")
    func hiddenActivePane() throws {
        defer { try? FileManager.default.removeItem(atPath: directory) }
        var sessions = AccountSessions()
        sessions.addTab(in: "/work/alpha")
        let first = try #require(sessions.activePane?.id)
        sessions.split(.right)
        sessions.toggleFill()
        let filling = try #require(sessions.activePane?.id)
        try file.save(["account": sessions], frontAccount: nil)
        #expect(file.load().keptFile == nil)
        let text = try String(contentsOfFile: path, encoding: .utf8)
        let place = "\"filledPaneID\" : \""
        #expect(text.contains(place + filling.uuidString))
        let damaged = text.replacingOccurrences(of: place + filling.uuidString, with: place + first.uuidString)
        try write(damaged)
        let kept = try #require(file.load().keptFile)
        #expect(try String(contentsOfFile: "\(directory)/\(kept)", encoding: .utf8) == damaged)
    }

    // spectra-scenario: session-restore / A file that cannot be used / files that are kept
    @Test("a file with something else than an id is not used", arguments: [true, false])
    func ids(isDamaged: Bool) throws {
        defer { try? FileManager.default.removeItem(atPath: directory) }
        var sessions = AccountSessions()
        sessions.addTab(in: "/work/alpha")
        let id = UUID().uuidString.lowercased()
        sessions.update(pane: sessions.activePane!.id) { $0.conversation = isDamaged ? "x" : id }
        try file.save(["account": sessions], frontAccount: nil)
        #expect((file.load().keptFile != nil) == isDamaged)
    }

    @Test("a file with one id for two borders is not used")
    func borders() throws {
        defer { try? FileManager.default.removeItem(atPath: directory) }
        var sessions = AccountSessions()
        sessions.addTab(in: "/work/alpha")
        sessions.split(.right)
        sessions.split(.down)
        try file.save(["account": sessions], frontAccount: nil)
        let borders = try #require(sessions.activeTab?.layout.borders().map(\.id.uuidString))
        #expect(borders.count == 2)
        let text = try String(contentsOfFile: path, encoding: .utf8)
        try write(text.replacingOccurrences(of: borders[0], with: borders[1]))
        #expect(file.load().keptFile != nil)
    }

    // spectra-scenario: session-restore / A file that cannot be used / files that are kept
    @Test("a file with a pane without a size is not used", arguments: ["0", "1", "0.5"])
    func paneWithoutSize(fraction: String) throws {
        defer { try? FileManager.default.removeItem(atPath: directory) }
        var sessions = AccountSessions()
        sessions.addTab(in: "/work/alpha")
        sessions.split(.right)
        try file.save(["account": sessions], frontAccount: nil)
        let text = try String(contentsOfFile: path, encoding: .utf8)
        #expect(text.contains(#""fraction" : 0.5"#))
        try write(text.replacingOccurrences(of: #""fraction" : 0.5"#, with: #""fraction" : \#(fraction)"#))
        #expect((file.load().keptFile == nil) == (fraction == "0.5"))
    }

    @Test("a file with an impossible tab is not used", arguments: ["activePaneID", "layout", "activeTabID"])
    func impossibleTab(broken: String) throws {
        defer { try? FileManager.default.removeItem(atPath: directory) }
        var sessions = AccountSessions()
        sessions.open("/work/alpha")
        sessions.addTab(in: "/work/alpha")
        try file.save(["account": sessions], frontAccount: nil)
        let text = try String(contentsOfFile: path, encoding: .utf8)
        let id = try #require(
            broken == "activeTabID" ? sessions.activeTab?.id.uuidString : sessions.activePane?.id.uuidString)
        // The id in one place no longer names a pane of the tab.
        let place = broken == "layout" ? "\"_0\" : \"\(id)" : "\"\(broken)\" : \"\(id)"
        #expect(text.contains(place))
        try write(text.replacingOccurrences(
            of: place, with: place.replacingOccurrences(of: id, with: UUID().uuidString)))
        #expect(file.load().keptFile != nil)
    }

    @Test("a file whose active project is missing is not used")
    func missingProject() throws {
        defer { try? FileManager.default.removeItem(atPath: directory) }
        var sessions = AccountSessions()
        sessions.open("/work/alpha")
        try file.save(["account": sessions], frontAccount: nil)
        let text = try String(contentsOfFile: path, encoding: .utf8)
        let place = #""activeProjectPath" : ""#
        #expect(text.contains(place))
        try write(text.replacingOccurrences(of: place, with: place + "/gone"))
        #expect(file.load().keptFile != nil)
    }

    @Test("a file that cannot be moved away is not replaced")
    func inTheWay() throws {
        let files = FileManager.default
        defer {
            try? files.setAttributes([.posixPermissions: 0o700], ofItemAtPath: directory)
            try? files.removeItem(atPath: directory)
        }
        try write("damaged")
        try files.setAttributes([.posixPermissions: 0o500], ofItemAtPath: directory)
        let file = self.file
        let loaded = file.load()
        #expect(loaded.keptFile == nil && loaded.isInTheWay)
        #expect(throws: (any Error).self) { try file.save([:], frontAccount: nil) }

        // As soon as it can be, it is moved and saving works.
        try files.setAttributes([.posixPermissions: 0o700], ofItemAtPath: directory)
        try file.save([:], frontAccount: "a")
        let kept = try #require(try otherFiles().first)
        #expect(try String(contentsOfFile: "\(directory)/\(kept)", encoding: .utf8) == "damaged")
        #expect(file.load().frontAccount == "a")
    }

    @Test("a file with one pane in two places is kept and not used")
    func onePaneTwice() throws {
        let directory = NSTemporaryDirectory() + "logos-twice-\(UUID().uuidString)"
        defer { try? FileManager.default.removeItem(atPath: directory) }
        let file = SessionStateFile(persistence: SettingsPersistence(directory: directory))
        var sessions = AccountSessions()
        sessions.addTab(in: "/work/alpha")
        try file.save(["a": sessions, "b": sessions], frontAccount: nil)
        let loaded = file.load()
        #expect(loaded.accounts.isEmpty)
        #expect(loaded.keptFile != nil)
    }
}
