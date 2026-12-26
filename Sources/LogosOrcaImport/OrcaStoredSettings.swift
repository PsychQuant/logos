import Foundation

/// What is taken from the database: the settings Logos can import and the names of the
/// others. The settings document also holds cookies and tokens, so every query names the
/// values it wants.
struct OrcaStoredSettings {

    struct Project: Equatable {
        var path: String?
        var name: String?
        var isRemote: Bool
        var isHidden: Bool
    }

    var values: [String: OrcaValue] = [:]
    var names: [String] = []
    /// The command and the arguments for `claude`. Orca keeps those of other agents beside
    /// them, and those stay in the database.
    var command: OrcaValue?
    var arguments: OrcaValue?
    var projects: [Project] = []

    init(_ connection: OrcaDatabaseConnection) throws {
        guard case .integer(let version) = try connection.rows("PRAGMA user_version").first?.first
        else { throw OrcaImportError.notADatabase }
        guard version == OrcaProfileDatabase.supportedVersion else {
            throw OrcaImportError.unsupportedVersion(version)
        }

        guard try Self.type(of: "settings", connection) == "object" else {
            throw OrcaImportError.unexpectedStructure
        }
        let settings = "FROM profile_state_documents, json_each(payload) WHERE domain = 'settings'"
        names = try connection.rows("SELECT key \(settings)").compactMap(\.first?.text)

        let wanted = OrcaSettingName.allCases.map(\.rawValue)
        let list = Array(repeating: "?", count: wanted.count).joined(separator: ", ")
        let rows = try connection.rows(
            "SELECT key, type, json_each.value \(settings) AND key IN (\(list))", wanted)
        for row in rows {
            if let name = row[0].text, let type = row[1].text {
                values[name] = try Self.value(type: type, row[2])
            }
        }
        command = try Self.claudeEntry(of: OrcaSettingName.commands, connection)
        arguments = try Self.claudeEntry(of: OrcaSettingName.arguments, connection)
        projects = try Self.projects(connection)
    }

    private static func type(
        of domain: String, _ connection: OrcaDatabaseConnection
    ) throws -> String? {
        try connection.rows(
            "SELECT json_type(payload) FROM profile_state_documents WHERE domain = ?", [domain]
        ).first?.first?.text
    }

    private static func claudeEntry(
        of setting: String, _ connection: OrcaDatabaseConnection
    ) throws -> OrcaValue? {
        let row = try connection.rows("""
            SELECT json_type(payload, '$.\(setting).claude'),
                   json_extract(payload, '$.\(setting).claude')
            FROM profile_state_documents WHERE domain = 'settings'
            """).first
        guard let row, let type = row[0].text else { return nil }
        return try value(type: type, row[1])
    }

    private static func projects(_ connection: OrcaDatabaseConnection) throws -> [Project] {
        switch try type(of: "repos", connection) {
        case nil: return []   // Orca has not saved a project yet.
        case "array": break
        default: throw OrcaImportError.unexpectedStructure
        }
        return try connection.rows("""
            SELECT json_extract(project.value, '$.path'),
                   json_extract(project.value, '$.displayName'),
                   json_extract(project.value, '$.connectionId'),
                   json_extract(project.value, '$.executionHostId'),
                   json_extract(project.value, '$.hiddenAt')
            FROM profile_state_documents, json_each(payload) AS project
            WHERE domain = 'repos' AND project.type = 'object'
            ORDER BY CAST(project.key AS INTEGER)
            """).map { row in
                Project(
                    path: row[0].text,
                    name: row[1].text,
                    isRemote: row[2] != .null || (row[3] != .null && row[3] != .text("local")),
                    isHidden: row[4] != .null)
            }
    }

    private static func value(
        type: String, _ column: OrcaDatabaseConnection.Column
    ) throws -> OrcaValue {
        switch (type, column) {
        case ("true", _): return .bool(true)
        case ("false", _): return .bool(false)
        case ("integer", .integer(let number)): return .number(Double(number))
        case ("integer", .real(let number)), ("real", .real(let number)): return .number(number)
        case ("text", .text(let text)): return .string(text)
        case ("object", .text(let json)), ("array", .text(let json)):
            guard let parsed = try? JSONSerialization.jsonObject(with: Data(json.utf8)) else {
                throw OrcaImportError.unexpectedStructure
            }
            return OrcaValue(json: parsed)
        default: return .null
        }
    }
}
