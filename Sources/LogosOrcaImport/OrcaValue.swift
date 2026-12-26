import Foundation

/// A setting as Orca stores it, before it is checked.
enum OrcaValue: Equatable {
    case string(String)
    case number(Double)
    case bool(Bool)
    case object([String: OrcaValue])
    case list([OrcaValue])
    case null

    /// From an object of `JSONSerialization`.
    init(json: Any) {
        switch json {
        case let text as String:
            self = .string(text)
        case let number as NSNumber:
            // `true` also passes for the number 1, so the exact type decides.
            self = CFGetTypeID(number) == CFBooleanGetTypeID()
                ? .bool(number.boolValue) : .number(number.doubleValue)
        case let object as [String: Any]:
            self = .object(object.mapValues(OrcaValue.init(json:)))
        case let list as [Any]:
            self = .list(list.map(OrcaValue.init(json:)))
        default:
            self = .null
        }
    }

    var string: String? { if case .string(let value) = self { value } else { nil } }
    var number: Double? { if case .number(let value) = self { value } else { nil } }
    var bool: Bool? { if case .bool(let value) = self { value } else { nil } }
    var object: [String: OrcaValue]? { if case .object(let value) = self { value } else { nil } }
    var list: [OrcaValue]? { if case .list(let value) = self { value } else { nil } }
}
