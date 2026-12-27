import Foundation

/// The arguments with which Logos starts `claude`, so that it knows which conversation the pane is
/// in (#152).
struct SessionLaunch: Equatable {
    /// Those of Logos and then the saved ones, which can end in an option that takes any number of
    /// values.
    let arguments: [String]
    /// The conversation `claude` starts in, if that is known.
    let conversation: String?
    let asksForReports: Bool

    /// - Parameters:
    ///   - conversation: The one to continue; `nil` starts a new one.
    ///   - newID: The id a new conversation gets.
    ///   - saved: The launch arguments of the user, which decide when they name a conversation.
    ///   - isAnew: The user asked for a new conversation, which goes before the saved arguments.
    init(continuing conversation: String?, newID: String, saved: [String], isAnew: Bool = false) {
        let saved = isAnew ? Self.withoutConversation(saved) : saved
        var arguments: [String] = []
        if saved.contains(where: Self.decidesConversation) {
            self.conversation = Self.namedConversation(in: saved)
        } else if let conversation {
            arguments = ["--resume", conversation]
            self.conversation = conversation
        } else {
            arguments = ["--session-id", newID]
            self.conversation = newID
        }
        // Of two `--settings`, `claude` reads only the last.
        asksForReports = !saved.contains { Self.names($0, "--settings") }
        if asksForReports { arguments += ["--settings", ConversationReports.settings] }
        self.arguments = arguments + saved
    }

    /// Options with a value, which `--resume` and `--from-pr` can also go without.
    private static let withValue = ["--session-id", "--resume", "--from-pr", "-r"]
    private static let withoutValue = ["--continue", "--fork-session", "-c"]

    private static func decidesConversation(_ argument: String) -> Bool {
        (withValue + withoutValue).contains { Self.names(argument, $0) } || isShortResume(argument)
    }

    /// `-r4444`
    private static func isShortResume(_ argument: String) -> Bool {
        argument.hasPrefix("-r") && argument.count > 2
    }

    private static func names(_ argument: String, _ option: String) -> Bool {
        argument == option || argument.hasPrefix(option + "=")
    }

    private static func withoutConversation(_ arguments: [String]) -> [String] {
        var kept: [String] = []
        var mayBeValue = false
        for argument in arguments {
            defer { mayBeValue = withValue.contains(argument) }
            if mayBeValue, !argument.hasPrefix("-") { continue }
            if !decidesConversation(argument) { kept.append(argument) }
        }
        return kept
    }

    /// The id the arguments give, unless `claude` picks the conversation or makes another one.
    private static func namedConversation(in arguments: [String]) -> String? {
        guard !arguments.contains(where: { argument in
            withoutValue.contains(argument) || names(argument, "--from-pr")
        }) else { return nil }
        for (index, argument) in arguments.enumerated() {
            let value: String?
            if withValue.contains(argument) {
                value = arguments.indices.contains(index + 1) ? arguments[index + 1] : nil
            } else if argument.hasPrefix("--resume=") || argument.hasPrefix("--session-id=") {
                value = String(argument.drop { $0 != "=" }.dropFirst())
            } else if isShortResume(argument) {
                value = String(argument.dropFirst(2))
            } else {
                continue
            }
            return value.flatMap { UUID(uuidString: $0) == nil ? nil : $0 }
        }
        return nil
    }
}
