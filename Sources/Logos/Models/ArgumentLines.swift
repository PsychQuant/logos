/// The text in which the settings show a list of arguments: one per line, and `""` for an
/// empty argument, which would otherwise be invisible (#130).
enum ArgumentLines {

    private static let empty = "\"\""

    static func text(for arguments: [String]) -> String {
        arguments.map { $0.isEmpty ? empty : $0 }.joined(separator: "\n")
    }

    static func arguments(in text: String) -> [String] {
        text.split(whereSeparator: \.isNewline).map { $0 == empty ? "" : String($0) }
    }
}
