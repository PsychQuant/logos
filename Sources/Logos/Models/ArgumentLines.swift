import Foundation

/// The text in which the settings show a list of arguments, one per line (#130). An argument
/// that would not survive that is written as a JSON string: an empty one, one with a line
/// break, and one that starts with a double quote, which marks such a line.
enum ArgumentLines {

    static func text(for arguments: [String]) -> String {
        arguments.map { argument in
            let isPlain = !argument.isEmpty && !argument.hasPrefix("\"") && !argument.contains(where: \.isNewline)
            return isPlain ? argument : quoted(argument)
        }.joined(separator: "\n")
    }

    static func arguments(in text: String) -> [String] {
        text.split(whereSeparator: \.isNewline).map { line in
            guard line.hasPrefix("\""),
                  let argument = try? JSONDecoder().decode(String.self, from: Data(line.utf8))
            else { return String(line) }
            return argument
        }
    }

    private static func quoted(_ argument: String) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .withoutEscapingSlashes
        // Encoding a string cannot fail. JSON leaves these three line breaks as they are.
        let json = (try? encoder.encode(argument)).map { String(decoding: $0, as: UTF8.self) } ?? "\"\""
        return ["\u{85}": "\\u0085", "\u{2028}": "\\u2028", "\u{2029}": "\\u2029"]
            .reduce(json) { $0.replacing($1.key, with: $1.value) }
    }
}
