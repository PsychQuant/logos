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
        return (kept, kept.count != arguments.count)
    }
}
