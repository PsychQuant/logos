import Foundation

/// The settings file of a profile: a flat object with names such as `terminal.fontSize`.
/// Only settings that have such a name are taken from it. Orca keeps commands and paths out
/// of this file, because people share it, and so does Logos.
struct OrcaSettingsFile {

    private var entries: [String: OrcaValue] = [:]
    /// The names of everything else in the file.
    private(set) var otherNames: [String] = []

    /// By published and by internal name.
    private static let settings: [String: OrcaSettingName] = OrcaSettingName.allCases
        .reduce(into: [:]) { settings, setting in
            guard let name = setting.publishedName else { return }
            settings[name] = setting
            settings[setting.rawValue] = setting
        }

    init() {}

    init(contentsOf url: URL) throws {
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        guard let data = try? Data(contentsOf: url),
              let text = String(data: data, encoding: .utf8)
        else { throw OrcaImportError.unreadableSettingsFile }
        // Orca takes a blank file for one without settings.
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        guard let json = try? JSONSerialization.jsonObject(with: data, options: .json5Allowed),
              let object = json as? [String: Any]
        else { throw OrcaImportError.unreadableSettingsFile }
        for (name, json) in object {
            guard let setting = Self.settings[name] else {
                otherNames.append(name)
                continue
            }
            let value = OrcaValue(json: json)
            guard value != .null else { continue }
            entries[name] = !setting.accepts(value) ? .refused
                : setting.isOnlyReported ? .bool(true) : value
        }
    }

    /// The first releases with this file used Orca's internal names. The published name
    /// wins, unless only the value under the internal one is usable.
    func value(of setting: OrcaSettingName) -> OrcaValue? {
        guard let published = setting.publishedName else { return nil }
        let current = entries[published]
        let older = entries[setting.rawValue]
        return current == .refused ? older ?? current : current ?? older
    }
}
