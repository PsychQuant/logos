import Foundation

/// What is taken from the database: the settings Logos can import and the names of the
/// others. The settings document also holds cookies and tokens, so every query names the
/// values it wants and takes them only when they have the type of the setting.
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

        guard try Self.type(of: OrcaSettingName.settings, connection) == "object" else {
            throw OrcaImportError.unexpectedStructure
        }
        let settings = "FROM profile_state_documents, json_each(payload) WHERE domain = 'settings'"
        names = try connection.rows("SELECT key \(settings)").compactMap(\.first?.text)

        for setting in OrcaSettingName.allCases {
            let types = setting.types.map { "'\($0)'" }.joined(separator: ", ")
            let row = try connection.rows("""
                SELECT type, CASE WHEN type IN (\(types)) AND type NOT IN ('object', 'array')
                             THEN \(setting.isOnlyReported ? "true" : "json_each.value") END
                \(settings) AND key = ?
                """, [setting.rawValue]).first
            guard let type = row?.first?.text, type != "null" else { continue }
            guard setting.types.contains(type), let row else {
                values[setting.rawValue] = .refused
                continue
            }
            let value: OrcaValue = switch type {
            case "object": .object(try Self.colors(at: "$.\(setting.rawValue)", connection))
            case "array": .list(try Self.themes(at: "$.\(setting.rawValue)", connection))
            case "true": .bool(true)
            case "false": .bool(false)
            case _ where setting.isOnlyReported: .bool(true)
            default: Self.value(row[1])
            }
            values[setting.rawValue] = setting.accepts(value) ? value : .refused
        }
        command = try Self.claudeEntry(of: OrcaSettingName.commands, connection)
        arguments = try Self.claudeEntry(of: OrcaSettingName.arguments, connection)
        projects = try Self.projects(connection)
    }

    private static func type(
        of domain: String, _ connection: OrcaDatabaseConnection
    ) throws -> String? {
        let documents = try connection.rows(
            "SELECT coalesce(json_type(payload), '') FROM profile_state_documents WHERE domain = ?",
            [domain])
        guard documents.count < 2 else { throw OrcaImportError.unexpectedStructure }
        return documents.first?.first?.text
    }

    private static func colors(
        at path: String, _ connection: OrcaDatabaseConnection
    ) throws -> [String: OrcaValue] {
        try texts(OrcaPalette.colorNames, at: path, connection)
    }

    /// The user's own themes, with nothing but their names and colors.
    private static func themes(
        at path: String, _ connection: OrcaDatabaseConnection
    ) throws -> [OrcaValue] {
        let count = try connection.rows("""
            SELECT json_array_length(payload, ?) FROM profile_state_documents WHERE domain = 'settings'
            """, [path]).first?.first
        guard case .integer(let count) = count else { return [] }
        return try (0..<count).map { index in
            var theme = try texts(["id", "name", "source"], at: "\(path)[\(index)]", connection)
            theme["terminal"] = .object(try colors(at: "\(path)[\(index)].terminal", connection))
            return .object(theme)
        }
    }

    /// The named entries of an object. Only text leaves the database; an entry of any other
    /// type is refused.
    private static func texts(
        _ names: [String], at path: String, _ connection: OrcaDatabaseConnection
    ) throws -> [String: OrcaValue] {
        let list = Array(repeating: "?", count: names.count).joined(separator: ", ")
        let rows = try connection.rows("""
            SELECT key, type, CASE type WHEN 'text' THEN json_each.value END
            FROM profile_state_documents, json_each(payload, ?)
            WHERE domain = 'settings' AND type != 'null' AND key IN (\(list))
            """, [path] + names)
        return rows.reduce(into: [:]) { entries, row in
            guard let name = row[0].text else { return }
            entries[name] = row[2].text.map(OrcaValue.string) ?? .refused
        }
    }

    private static func claudeEntry(
        of setting: String, _ connection: OrcaDatabaseConnection
    ) throws -> OrcaValue? {
        let row = try connection.rows("""
            SELECT json_type(payload, '$.\(setting)') FROM profile_state_documents WHERE domain = 'settings'
            """).first
        guard let type = row?.first?.text, type != "null" else { return nil }
        guard type == "object" else { return .refused }
        return try texts(["claude"], at: "$.\(setting)", connection)["claude"]
    }

    private static func projects(_ connection: OrcaDatabaseConnection) throws -> [Project] {
        switch try type(of: OrcaSettingName.projects, connection) {
        case nil: return []   // Orca has not saved a project yet.
        case "array": break
        default: throw OrcaImportError.unexpectedStructure
        }
        let text = { (field: String) in
            "CASE json_type(entry, '$.\(field)') WHEN 'text' THEN json_extract(entry, '$.\(field)') END"
        }
        // An entry that is not an object becomes an empty one, so that it is counted.
        // Of a project that stays in Orca only that it is there is read.
        return try connection.rows("""
            SELECT CASE WHEN NOT remote AND NOT hidden THEN \(text("path")) END,
                   CASE WHEN NOT remote AND NOT hidden THEN \(text("displayName")) END,
                   remote, hidden
            FROM (SELECT entry, position,
                         json_extract(entry, '$.connectionId') IS NOT NULL
                           OR ifnull(json_extract(entry, '$.executionHostId'), 'local') != 'local'
                           AS remote,
                         json_extract(entry, '$.hiddenAt') IS NOT NULL AS hidden
                  FROM (SELECT CASE project.type WHEN 'object' THEN project.value ELSE '{}' END AS entry,
                               CAST(project.key AS INTEGER) AS position
                        FROM profile_state_documents, json_each(payload) AS project
                        WHERE domain = 'repos'))
            ORDER BY position
            """).map { row in
                Project(
                    path: row[0].text,
                    name: row[1].text,
                    isRemote: row[2] == .integer(1),
                    isHidden: row[3] == .integer(1))
            }
    }

    private static func value(_ column: OrcaDatabaseConnection.Column) -> OrcaValue {
        switch column {
        case .integer(let number): .number(Double(number))
        case .real(let number): .number(number)
        case .text(let text): .string(text)
        case .null: .refused
        }
    }
}
