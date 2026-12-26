import Foundation

/// Where the Orca profile in use keeps its settings.
struct OrcaLocations: Equatable {
    var database: URL
    /// Orca writes this only for settings the user keeps in a file, so it can be missing.
    var settingsFile: URL

    private static let defaultProfile = "local-default"

    static func find(home: URL) throws -> OrcaLocations {
        let orca = home.appending(path: "Library/Application Support/orca")
        let profile = try activeProfile(index: orca.appending(path: "orca-profile-index.json"))
        let folder = orca.appending(path: "profiles").appending(path: profile)
        let locations = OrcaLocations(
            database: folder.appending(path: "profile-state.db"),
            settingsFile: profile == defaultProfile
                ? home.appending(path: ".orca/settings.json")
                : folder.appending(path: "settings.json"))
        guard FileManager.default.fileExists(atPath: locations.database.path) else {
            throw OrcaImportError.notFound
        }
        return locations
    }

    private static func activeProfile(index: URL) throws -> String {
        guard FileManager.default.fileExists(atPath: index.path) else { return defaultProfile }
        struct Index: Decodable { var activeProfileId: String }
        guard let data = try? Data(contentsOf: index),
              let id = try? JSONDecoder().decode(Index.self, from: data).activeProfileId,
              // The name of one folder: the index must not lead out of `profiles`.
              !["", ".", ".."].contains(id), !id.contains("/"), !id.contains("\0")
        else { throw OrcaImportError.unreadableIndex }
        return id
    }
}
