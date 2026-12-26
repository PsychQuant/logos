import Foundation

/// Splits a command the way a shell would, for commands that need nothing else from a
/// shell. Orca runs these texts in one; Logos starts `claude` directly, so anything a shell
/// would expand, redirect or chain is refused rather than passed on as a literal.
enum OrcaCommandLine {

    private static let shellCharacters: Set<Character> = [
        "|", "&", ";", "<", ">", "(", ")", "{", "}", "[", "]", "*", "?", "!"
    ]
    /// These start `claude` in one particular session, or without a terminal at all. As a
    /// default for every launch they fail from the second one on.
    private static let sessionOptions: Set<String> = [
        "--session-id", "--resume", "-r", "--continue", "-c", "--print", "-p"
    ]

    static func words(
        in text: String, home: String, startsWithProgram: Bool
    ) throws(NotImported.Reason) -> [String] {
        let words = try split(text.trimmingCharacters(in: .whitespacesAndNewlines), home: home)
        // Anywhere in the command, because `env` and other wrappers take assignments too.
        if startsWithProgram,
           words.contains(where: { $0.prefixMatch(of: /[A-Za-z_][A-Za-z0-9_]*=/) != nil }) {
            throw .setsEnvironment
        }
        let options = words.dropFirst(startsWithProgram ? 1 : 0)
            .map { String($0.prefix { $0 != "=" }) }
        guard sessionOptions.isDisjoint(with: options) else { throw .fixedSession }
        return words
    }

    private static func split(
        _ text: String, home: String
    ) throws(NotImported.Reason) -> [String] {
        var words: [String] = []
        var word: String?
        var quote: Character?
        var characters = Array(text)[...]

        while let character = characters.popFirst() {
            // Newlines chain commands, and `$` and backquotes expand even inside quotes.
            guard !character.isNewline, character != "$", character != "`", character != "\0" else {
                throw .needsShell
            }
            if let open = quote {
                if character == open {
                    quote = nil
                } else if character == "\\", open == "\"" {
                    // Inside double quotes a shell drops the backslash only before these.
                    guard let next = characters.popFirst(), next == "\"" || next == "\\" else {
                        throw .needsShell
                    }
                    word?.append(next)
                } else {
                    word?.append(character)
                }
            } else if character.isWhitespace {
                if let finished = word { words.append(finished) }
                word = nil
            } else if character == "\"" || character == "'" {
                quote = character
                word = word ?? ""
            } else if character == "\\" {
                guard let next = characters.popFirst(), !next.isNewline, next != "\0" else {
                    throw .needsShell
                }
                word = (word ?? "") + String(next)
            } else if shellCharacters.contains(character) {
                throw .needsShell
            } else if word == nil, character == "#" {
                throw .needsShell   // The rest is a comment.
            } else if word == nil, character == "~" {
                guard characters.isEmpty || characters.first == "/" || characters.first == " " else {
                    throw .needsShell   // Another user's home folder.
                }
                word = home
            } else {
                word = (word ?? "") + String(character)
            }
        }
        guard quote == nil else { throw .needsShell }
        if let word { words.append(word) }
        return words
    }
}

extension NotImported.Reason: Error {}
