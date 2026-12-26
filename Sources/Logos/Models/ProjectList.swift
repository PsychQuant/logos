import Foundation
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
        projects = saved ?? []
    }

    public func add(_ added: [Project]) {
        update(adding(added))
    }

    public func remove(path: String) {
        update(projects.filter { $0.path != path })
    }

    /// The list as it would be with these projects added: known folders keep their place and
    /// name, new ones follow.
    func adding(_ added: [Project]) -> [Project] {
        var known = Set(projects.map(\.path))
        return projects + added.filter { known.insert($0.path).inserted }
    }

    /// Saves first and changes the list only when that worked.
    func commit(_ proposed: [Project]) throws {
        try persistence.save(proposed, to: Self.filename)
        projects = proposed
    }

    private func update(_ proposed: [Project]) {
        projects = proposed
        try? persistence.save(proposed, to: Self.filename)
    }
}
