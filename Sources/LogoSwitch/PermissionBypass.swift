import Foundation

/// The `claude` arguments that turn every permission prompt off. Logos keeps that choice in
/// a switch of its own, so these never belong in a list of ordinary arguments (#130).
public enum PermissionBypass {

    public static let flag = "--dangerously-skip-permissions"
    private static let modeOption = "--permission-mode"
    private static let bypassMode = "bypassPermissions"

    /// The arguments without those that turn prompts off, and whether there were any.
    public static func separate(
        from arguments: [String]
    ) -> (arguments: [String], requestsBypass: Bool) {
        // Removing one can bring the option and the value of another together, so this goes
        // on until there is nothing left to remove.
        var remaining = arguments
        while case let kept = withoutBypass(remaining), kept.count < remaining.count {
            remaining = kept
        }
        return (remaining, remaining.count != arguments.count)
    }

    private static func withoutBypass(_ arguments: [String]) -> [String] {
        var kept: [String] = []
        var index = arguments.startIndex
        while index < arguments.endIndex {
            let argument = arguments[index]
            let next = arguments.index(after: index)
            if argument == flag || argument == "\(modeOption)=\(bypassMode)" {
                index = next
            } else if argument == modeOption, next < arguments.endIndex,
                      arguments[next] == bypassMode {
                index = arguments.index(after: next)
            } else {
                kept.append(argument)
                index = next
            }
        }
        return kept
    }
}
