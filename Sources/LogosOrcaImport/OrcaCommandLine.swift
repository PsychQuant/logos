import Foundation

/// Splits a command the way a shell would, for commands that need nothing else from a
/// shell. Orca runs these texts in one; Logos starts `claude` directly, so anything a shell
/// would expand, redirect or chain is refused rather than passed on as a literal.
enum OrcaCommandLine {

    /// These start `claude` in one particular session, or without a terminal at all. As a
    /// default for every launch they fail from the second one on.
    private static let sessionOptions: Set<String> = [
        "--session-id", "--resume", "--continue", "--print"
    ]
    private static let shells: Set<String> = [
        "sh", "bash", "zsh", "dash", "ksh", "csh", "tcsh", "fish"
    ]

    static func words(
        in text: String, home: String, startsWithProgram: Bool
    ) throws(NotImported.Reason) -> [String] {
        let words = try split(text, home: home)
        var options = words[...]
        if startsWithProgram, let program = words.first {
            try check(program: program, in: words)
            options = options.dropFirst()
        }
        guard !options.contains(where: holdsJSON) else {
            throw .inlineSettings
        }
        guard !options.contains(where: choosesSession) else {
            throw .fixedSession
        }
        return words
    }

    /// The short options `-r`, `-c` and `-p` may have their value or another option attached.
    private static func choosesSession(_ word: String) -> Bool {
        sessionOptions.contains(String(word.prefix { $0 != "=" }))
            || word.prefixMatch(of: /-[rcp]/) != nil
    }

    /// Whether the word, or its value after `=`, is a JSON object. `claude` ignores white
    /// space before it.
    private static func holdsJSON(_ word: String) -> Bool {
        let value = word.split(separator: "=", maxSplits: 1).last ?? ""
        let ignored = CharacterSet.whitespacesAndNewlines.union(["\u{feff}"])
        return [word[...], value].contains {
            $0.trimmingCharacters(in: ignored).hasPrefix("{")
        }
    }

    /// A wrapper around `claude`, such as `env` or `nice`, can set variables or start a shell
    /// anywhere before it. After `claude` itself the same words are only its arguments.
    private static func check(program: String, in words: [String]) throws(NotImported.Reason) {
        let assigns = { (word: String) in word.prefixMatch(of: /[A-Za-z_][A-Za-z0-9_]*=/) != nil }
        let name = { (word: String) in (word as NSString).lastPathComponent }
        guard !assigns(program) else { throw .setsEnvironment }
        guard !name(program).hasPrefix("claude") else { return }
        guard !words.contains(where: assigns) else { throw .setsEnvironment }
        guard !words.contains(where: { shells.contains(name($0)) }) else { throw .needsShell }
    }

    /// Works on Unicode scalars like a shell, for which a quote followed by a combining
    /// accent is still a quote, and only a space or a tab separates words.
    private static func split(
        _ text: String, home: String
    ) throws(NotImported.Reason) -> [String] {
        let separators: Set<Unicode.Scalar> = [" ", "\t"]
        // `=` starts a path lookup in zsh, `#` a comment.
        let special = Set("|&;<>(){}[]*?!$`".unicodeScalars)
        let specialAtStart = Set("=#".unicodeScalars)

        var words: [String] = []
        var word: String.UnicodeScalarView?
        var quote: Unicode.Scalar?
        var rest = text.unicodeScalars[...]

        while let scalar = rest.popFirst() {
            // A line break ends a command, and an argument with one could not be edited later.
            guard !Character(scalar).isNewline, scalar != "\0" else { throw .needsShell }
            if let open = quote {
                if scalar == open {
                    quote = nil
                } else if open == "'" {
                    word?.append(scalar)
                } else if scalar == "\\" {
                    // Inside double quotes a shell drops the backslash only before these.
                    guard let next = rest.popFirst(), "\"\\$`".unicodeScalars.contains(next) else {
                        throw .needsShell
                    }
                    word?.append(next)
                } else if scalar == "$" || scalar == "`" {
                    throw .needsShell
                } else {
                    word?.append(scalar)
                }
            } else if separators.contains(scalar) {
                if let finished = word { words.append(String(finished)) }
                word = nil
            } else if scalar == "\"" || scalar == "'" {
                quote = scalar
                word = word ?? .init()
            } else if scalar == "\\" {
                guard let next = rest.popFirst(), !Character(next).isNewline, next != "\0" else {
                    throw .needsShell
                }
                word = word ?? .init()
                word?.append(next)
            } else if special.contains(scalar) || word == nil && specialAtStart.contains(scalar) {
                throw .needsShell
            } else if word == nil, scalar == "~" {
                // Anything else after it names another user's home folder.
                guard rest.first.map({ $0 == "/" || separators.contains($0) }) ?? true else {
                    throw .needsShell
                }
                word = home.unicodeScalars
            } else {
                word = word ?? .init()
                word?.append(scalar)
            }
        }
        guard quote == nil else { throw .needsShell }
        if let word { words.append(String(word)) }
        return words
    }
}

extension NotImported.Reason: Error {}
