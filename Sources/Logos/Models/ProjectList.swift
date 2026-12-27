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
        // `..` after a link leads out of the folder the link points to.
        let hasParent = (path as NSString).pathComponents.contains("..")
        let url = URL(fileURLWithPath: hasParent ? RealPath.of(path) : path).standardizedFileURL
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

    /// Whether a change could be saved now, for what cannot be undone when it could not.
    func checkSaving() throws { try save(projects) }

    /// Puts a project where another one is.
    public func move(path: String, to index: Int) throws {
        guard let moved = projects.first(where: { $0.path == path }), projects.indices.contains(index)
        else { return }
        var proposed = projects.filter { $0.path != path }
        proposed.insert(moved, at: index)
        if proposed != projects { try save(proposed) }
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
        try persistence.save(proposed, to: Self.filename, isReplacing: true)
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
