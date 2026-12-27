/// The arguments Logos adds when it starts `claude`, so that it knows which conversation the
/// pane is in (#152).
struct SessionLaunch: Equatable {
    /// These go before the saved arguments, which can end in an option that takes any number
    /// of values.
    let arguments: [String]
    /// The conversation `claude` starts in, if Logos decides that.
    let conversation: String?
    let asksForReports: Bool

    /// - Parameters:
    ///   - conversation: The one to continue; `nil` starts a new one.
    ///   - newID: The id a new conversation gets.
    ///   - saved: The launch arguments of the user, which decide when they name a conversation.
    init(continuing conversation: String?, newID: String, saved: [String]) {
        var arguments: [String] = []
        if saved.contains(where: Self.decidesConversation) {
            self.conversation = nil
        } else if let conversation {
            arguments = ["--resume", conversation]
            self.conversation = conversation
        } else {
            arguments = ["--session-id", newID]
            self.conversation = newID
        }
        // Of two `--settings`, `claude` reads only the last.
        asksForReports = !saved.contains { Self.is($0, "--settings") }
        if asksForReports { arguments += ["--settings", ConversationReports.settings] }
        self.arguments = arguments
    }

    private static func decidesConversation(_ argument: String) -> Bool {
        argument == "-c" || (argument.hasPrefix("-r") && !argument.hasPrefix("--"))
            || ["--session-id", "--resume", "--continue", "--fork-session", "--from-pr"]
                .contains { Self.is(argument, $0) }
    }

    private static func `is`(_ argument: String, _ option: String) -> Bool {
        argument == option || argument.hasPrefix(option + "=")
    }
}
