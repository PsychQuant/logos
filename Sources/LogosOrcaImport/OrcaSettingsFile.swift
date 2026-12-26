import Foundation

/// The settings file of a profile: a flat object with names such as `terminal.fontSize`.
/// Only settings that have such a name are read from it. Orca keeps commands and paths out
/// of this file, because people share it, and so does Logos.
struct OrcaSettingsFile {

    private var entries: [String: OrcaValue] = [:]

    init(contentsOf url: URL) throws {
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        guard let data = try? Data(contentsOf: url),
              let text = String(data: data, encoding: .utf8)
        else { throw OrcaImportError.unreadableSettingsFile }
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        guard let json = try? JSONSerialization.jsonObject(with: data, options: .json5Allowed),
              let object = OrcaValue(json: json).object
        else { throw OrcaImportError.unreadableSettingsFile }
        entries = object
    }

    /// The first releases with this file used Orca's internal names. The published name
    /// wins, unless only the value under the internal one is usable.
    func value(of setting: OrcaSettingName) -> OrcaValue? {
        guard let published = setting.publishedName else { return nil }
        let current = entries[published]
        let older = entries[setting.rawValue]
        if let current, setting.accepts(current) { return current }
        if let older, setting.accepts(older) { return older }
        return current ?? older
    }
}
