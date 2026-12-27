import Foundation

/// JSONSerialization bridges booleans and integers through NSNumber.
/// Check the JSON kind before conversion so true and 1.0 never select slot 1.
enum CswapSchema {
    static let version = 1

    static func integer(_ value: Any?) -> Int? {
        guard let number = value as? NSNumber,
              CFGetTypeID(number) == CFNumberGetTypeID(),
              !CFNumberIsFloatType(number) else { return nil }
        return number as? Int
    }

    static func boolean(_ value: Any?) -> Bool? {
        guard let number = value as? NSNumber,
              CFGetTypeID(number) == CFBooleanGetTypeID() else { return nil }
        return number.boolValue
    }
}

enum CswapListError: Error, Equatable {
    case commandFailed
    case unsupportedSchema
    case invalidList
}

struct CswapIdentity: Hashable, Sendable {
    let number: Int
    let email: String
    let organizationUuid: String
}

struct CswapAccount: Identifiable, Equatable, Sendable {
    let id: CswapIdentity
    let organizationName: String?
    let alias: String?
    let active: Bool
    let usageStatus: String?
    let usage: CswapUsage?
    let threshold: UsageLimits.AccountThreshold
    let rotationDisabled: Bool?

    func matches(_ query: String) -> Bool {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if term.first == "#", let number = Int(term.dropFirst()) { return number == id.number }
        return term.isEmpty
            || String(id.number).contains(term)
            || id.email.localizedCaseInsensitiveContains(term)
            || alias?.localizedCaseInsensitiveContains(term) == true
            || organizationName?.localizedCaseInsensitiveContains(term) == true
    }
}

struct CswapUsageWindow: Equatable, Sendable {
    let pct: Double?
    let resetsAt: String?
    let name: String?
}

struct CswapUsage: Equatable, Sendable {
    /// A reported window with an unknown percentage still applies. Only a
    /// successful response that omits the key can indicate no session cap.
    let omitsFiveHourLimit: Bool
    let fiveHour: CswapUsageWindow?
    let sevenDay: CswapUsageWindow?
    let scoped: [CswapUsageWindow]?
}

struct CswapList: Equatable, Sendable {
    let accounts: [CswapAccount]
    var active: CswapAccount? { accounts.first(where: \.active) }

    static func decode(_ data: Data, exitCode: Int32) throws -> CswapList {
        guard exitCode == 0 else { throw CswapListError.commandFailed }
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw CswapListError.invalidList
        }
        guard CswapSchema.integer(object["schemaVersion"]) == CswapSchema.version else {
            throw CswapListError.unsupportedSchema
        }
        if let error = object["error"], !(error is NSNull) { throw CswapListError.commandFailed }
        guard let rows = object["accounts"] as? [[String: Any]],
              let activeField = object["activeAccountNumber"] else { throw CswapListError.invalidList }
        let activeNumber = CswapSchema.integer(activeField)
        guard activeNumber != nil || activeField is NSNull else { throw CswapListError.invalidList }

        var numbers = Set<Int>()
        let accounts = try rows.map { row in
            guard let number = CswapSchema.integer(row["number"]), number > 0,
                  numbers.insert(number).inserted,
                  let email = row["email"] as? String,
                  !email.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  let organization = row["organizationUuid"] as? String,
                  organization.isEmpty || !organization.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  let active = CswapSchema.boolean(row["active"]), active == (number == activeNumber)
            else { throw CswapListError.invalidList }

            return CswapAccount(
                id: CswapIdentity(number: number, email: email, organizationUuid: organization),
                organizationName: row["organizationName"] as? String,
                alias: row["alias"] as? String,
                active: active,
                usageStatus: row["usageStatus"] as? String,
                usage: CswapUsage(row["usage"]),
                threshold: UsageLimits.AccountThreshold(row["threshold"]),
                rotationDisabled: row["disabled"] == nil ? false : CswapSchema.boolean(row["disabled"])
            )
        }
        if let activeNumber, !numbers.contains(activeNumber) { throw CswapListError.invalidList }
        return CswapList(accounts: accounts)
    }
}

private extension CswapUsage {
    /// A malformed or absent measurement has no bearing on account identity.
    init?(_ value: Any?) {
        guard let usage = value as? [String: Any] else { return nil }
        omitsFiveHourLimit = usage["fiveHour"] == nil && (usage["rejected"] == nil || usage["rejected"] is NSNull)
        fiveHour = CswapUsageWindow(usage["fiveHour"])
        sevenDay = CswapUsageWindow(usage["sevenDay"])
        scoped = (usage["scoped"] as? [Any])?.compactMap { CswapUsageWindow($0) }
    }
}

private extension CswapUsageWindow {
    init?(_ value: Any?) {
        guard let window = value as? [String: Any] else { return nil }
        if let number = window["pct"] as? NSNumber, CFGetTypeID(number) == CFNumberGetTypeID() {
            pct = number.doubleValue
        } else {
            pct = nil
        }
        resetsAt = window["resetsAt"] as? String
        name = window["name"] as? String
    }
}
