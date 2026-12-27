import Foundation

/// Where every `claude` tells which conversation it is in (#152).
///
/// `claude` runs a command whenever a conversation starts, continues, is cleared or branches, and
/// hands it the id. The command is the same for all; an environment variable names the file for
/// one pane. It is given with `--settings` at launch, so no settings file of the user changes.
struct ConversationReports: Sendable {

    /// Belongs to one run of Logos.
    let directory: String

    private static let conversationVariable = "LOGOS_CONVERSATION_REPORT"

    /// The hook prints nothing: what it prints would become part of the conversation.
    static let settings: String = {
        let file = "\"$\(conversationVariable)\""
        let command = "cat > \(file).$$ 2>/dev/null && mv -f \(file).$$ \(file) 2>/dev/null; exit 0"
        let hook: [String: Any] = ["hooks": [["type": "command", "command": command]]]
        let data = try? JSONSerialization.data(
            withJSONObject: ["hooks": ["SessionStart": [hook]]],
            options: [.sortedKeys, .withoutEscapingSlashes])
        return String(decoding: data ?? Data("{}".utf8), as: UTF8.self)
    }()

    static func forThisRun() -> ConversationReports {
        ConversationReports(directory: NSTemporaryDirectory() + "logos-reports-\(UUID().uuidString)")
    }

    func environment(for pane: UUID) -> [String: String] {
        [
            Self.conversationVariable: conversationFile(of: pane),
            StatusLineChannel.reportVariable: statusFile(of: pane)
        ]
    }

    func conversationFile(of pane: UUID) -> String { "\(folder(of: pane))/conversation.json" }
    func statusFile(of pane: UUID) -> String { "\(folder(of: pane))/status.json" }

    /// Makes an empty folder for the reports of this pane. Reports name folders and files of the
    /// user, so nobody else may read them.
    func prepare(_ pane: UUID) throws {
        remove(pane)
        try FileManager.default.createDirectory(
            atPath: folder(of: pane), withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700])
    }

    func remove(_ pane: UUID) {
        try? FileManager.default.removeItem(atPath: folder(of: pane))
    }

    func removeAll() {
        try? FileManager.default.removeItem(atPath: directory)
    }

    /// The conversation `claude` last reported for this pane.
    func conversation(of pane: UUID) -> String? {
        Self.report(inFile: conversationFile(of: pane))?.conversation
    }

    static func report(inFile path: String) -> (conversation: String, transcript: String?)? {
        guard let data = FileManager.default.contents(atPath: path),
              let report = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              // It becomes an argument and part of a file name.
              let id = report["session_id"] as? String, UUID(uuidString: id) != nil
        else { return nil }
        return (id, report["transcript_path"] as? String)
    }

    private func folder(of pane: UUID) -> String { "\(directory)/\(pane.uuidString)" }
}
