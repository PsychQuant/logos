import Foundation

enum CswapPreview: Equatable, Sendable {
    case suggested(Int)
    case noChange
    case blocked

    /// Never forward a decoder error or an event message containing account data.
    enum Failure: Error { case unavailable }

    static func decode(
        _ data: Data, exitCode: Int32, matches: (Int, String) -> Bool
    ) throws -> CswapPreview {
        var target: (number: Int, email: String)?
        var sawEvent = false
        for line in data.split(separator: 0x0A) {
            guard let event = try? JSONSerialization.jsonObject(with: line) as? [String: Any],
                  CswapSchema.integer(event["schemaVersion"]) == CswapSchema.version,
                  event["error"] == nil || event["error"] is NSNull,
                  let kind = event["event"] as? String,
                  !kind.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw Failure.unavailable }
            sawEvent = true
            switch kind {
            case "switch":
                guard exitCode == 0, target == nil,
                      CswapSchema.boolean(event["dryRun"]) == true,
                      let to = event["to"] as? [String: Any],
                      let number = CswapSchema.integer(to["number"]), number > 0,
                      let email = to["email"] as? String,
                      !email.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw Failure.unavailable }
                target = (number, email)
            case "no-switch":
                // In priority mode cswap can skip a stale candidate before finding another.
                if exitCode == 0, target != nil || event["reason"] as? String != "stale-usage" {
                    throw Failure.unavailable
                }
            case "all-exhausted":
                guard exitCode == 3 else { throw Failure.unavailable }
            case "error":
                throw Failure.unavailable
            default:
                continue // Poll, diagnostics and future additive event kinds.
            }
        }

        guard sawEvent else { throw Failure.unavailable }
        switch exitCode {
        case 0:
            guard let target, matches(target.number, target.email) else { throw Failure.unavailable }
            return .suggested(target.number)
        case 2: return .noChange
        case 3: return .blocked
        default: throw Failure.unavailable
        }
    }
}
