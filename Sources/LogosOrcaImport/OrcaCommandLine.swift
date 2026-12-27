import Foundation

/// Splits a command the way a shell would, for commands that need nothing else from a
/// shell. Orca runs these texts in one; Logos starts `claude` directly, so anything a shell
/// would expand, redirect or chain is refused rather than passed on as a literal.
enum OrcaCommandLine {

    /// These start `claude` in one particular session, or without a terminal at all. They are
    /// of no use as a default for every launch.
    private static let sessionOptions: Set<String> = [
        "--session-id", "--resume", "--continue", "--print"
    ]
    /// Programs that start the one named in their arguments, some of them with other
    /// variables or through a shell.
    private static let starters: Set<String> = [
        "sh", "bash", "zsh", "dash", "ksh", "csh", "tcsh", "fish", "env", "nice", "nohup", "time",
        "timeout", "caffeinate", "arch", "sudo", "doas", "xargs", "exec", "command", "eval",
        "noglob", "nocorrect"
    ]

    static func words(
        in text: String, home: String, startsWithProgram: Bool
    ) throws(NotImported.Reason) -> [String] {
        let words = try split(text, home: home)
        var options = words[...]
        if startsWithProgram, let program = words.first {
            try check(program: program, arguments: words.dropFirst())
            options = options.dropFirst()
        }
        guard !options.contains(where: holdsJSON) else {
            throw .inlineSettings
        }
        guard !options.contains("--") else {
            throw .endsOptions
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

    /// Whether the word, or its value after `=`, is a JSON object or list. `claude` ignores
    /// white space before it.
    private static func holdsJSON(_ word: String) -> Bool {
        let value = word.split(separator: "=", maxSplits: 1).last ?? ""
        let ignored = CharacterSet.whitespacesAndNewlines.union(["\u{feff}"])
        return [word[...], value].contains {
            "{[".contains($0.trimmingCharacters(in: ignored).prefix(1)) && !$0.isEmpty
        }
    }

    /// The list of starters cannot be complete. A program that is not `claude` by its name is
    /// also refused when its arguments look like those of one.
    private static func check(
        program: String, arguments: ArraySlice<String>
    ) throws(NotImported.Reason) {
        let assigns = { (word: String) in word.prefixMatch(of: /[A-Za-z_][A-Za-z0-9_]*=/) != nil }
        guard !assigns(program) else { throw .setsEnvironment }
        guard !isStarter(program) else { throw .startsAnotherProgram }
        guard !(program as NSString).lastPathComponent.lowercased().hasPrefix("claude") else { return }
        guard !arguments.contains(where: { assigns($0) || isStarter($0) }) else {
            throw .startsAnotherProgram
        }
    }

    static func isStarter(_ program: String) -> Bool {
        starters.contains((program as NSString).lastPathComponent.lowercased())
    }

    /// Works on Unicode scalars like a shell, for which a quote followed by a combining
    /// accent is still a quote, and only a space or a tab separates words.
    private static func split(
        _ text: String, home: String
    ) throws(NotImported.Reason) -> [String] {
        let separators: Set<Unicode.Scalar> = [" ", "\t"]
        // `=` starts a path lookup in zsh, `#` a comment.
        let special = Set("|&;<>(){}[]*?!$`\n".unicodeScalars)
        let specialAtStart = Set("=#".unicodeScalars)

        var words: [String] = []
        var word: String.UnicodeScalarView?
        var quote: Unicode.Scalar?
        var rest = text.unicodeScalars[...]

        while let scalar = rest.popFirst() {
            guard scalar != "\0" else { throw .needsShell }
            if let open = quote {
                if scalar == open {
                    quote = nil
                } else if open == "'" {
                    word?.append(scalar)
                } else if scalar == "\\" {
                    guard let next = rest.popFirst(), next != "\n", next != "\0" else {
                        throw .needsShell
                    }
                    // Inside double quotes a shell drops the backslash only before these.
                    if !"\"\\$`".unicodeScalars.contains(next) { word?.append(scalar) }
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
                guard let next = rest.popFirst(), next != "\n", next != "\0" else {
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
