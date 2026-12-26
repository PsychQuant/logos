import Foundation
import LogoSwitch
import Observation

/// A folder the user works in, with the name shown for it.
public struct Project: Codable, Equatable, Identifiable, Sendable {
    /// Absolute, without `..` or a trailing slash, so that one folder has one spelling.
    public let path: String
    public let name: String
    public var id: String { path }

    public init(path: String, name: String) {
        let url = URL(fileURLWithPath: path).standardizedFileURL
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        self.path = url.path
        self.name = trimmed.isEmpty ? url.lastPathComponent : trimmed
    }
}

/// The saved projects, in the order they are shown (#130).
@Observable
@MainActor
public final class ProjectList {

    @ObservationIgnored private let persistence: SettingsPersistence
    private static let filename = "projects.json"

    public private(set) var projects: [Project]

    public init(persistence: SettingsPersistence = SettingsPersistence()) {
        self.persistence = persistence
        let saved: [Project]? = try? persistence.load(from: Self.filename)
        projects = []
        // The file can be edited by hand, so its entries are added like any others.
        projects = adding((saved ?? []).map { Project(path: $0.path, name: $0.name) })
    }

    /// Like `remove(path:)`, this saves first and changes the list only when that worked.
    public func add(_ added: [Project]) throws {
        try save(adding(added))
    }

    public func remove(path: String) throws {
        try save(projects.filter { $0.path != path })
    }

    /// A list as it would be with these projects added: known folders keep their place and
    /// name, new ones follow.
    func adding(_ added: [Project]) -> [Project] {
        Self.adding(added, to: projects)
    }

    /// One folder can have several names, through links or on a volume that ignores case.
    static func adding(_ added: [Project], to projects: [Project]) -> [Project] {
        var known = Set(projects.map { RealPath.of($0.path) })
        return projects + added.filter { known.insert(RealPath.of($0.path)).inserted }
    }

    private func save(_ proposed: [Project]) throws {
        try persistence.save(proposed, to: Self.filename)
        projects = proposed
    }

    /// See `TerminalConfig.add(_:to:)`.
    func add(_ proposed: [Project], to batch: inout SettingsBatch) throws {
        try batch.add(proposed, as: Self.filename)
    }

    func adopt(_ saved: [Project]) {
        projects = saved
    }
}

/// One project in the File menu, with what choosing it does.
struct ProjectMenuItem: Identifiable {
    let project: Project
    let workspace: WorkspaceModel

    var id: String { project.id }
    var title: String { project.name }

    @MainActor
    func open() async {
        await workspace.openWorkspaceAsync(at: project.path)
    }

    @MainActor
    static func items(_ list: ProjectList, _ workspace: WorkspaceModel) -> [ProjectMenuItem] {
        list.projects.map { ProjectMenuItem(project: $0, workspace: workspace) }
    }
}
