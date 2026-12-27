import Foundation

/// Two organizations can use the same email. Keep every test independent of local accounts.
enum CswapFixtures {
    static func list(active: Int = 2, secondOrganization: String = "studio") -> Data {
        Data("""
        {"schemaVersion":1,"activeAccountNumber":\(active),"accounts":[
          {"number":2,"email":"test@example.org","organizationUuid":"lab",
           "organizationName":"Lab","active":\(active == 2),"usageStatus":"unavailable"},
          {"number":7,"email":"test@example.org","organizationUuid":"\(secondOrganization)",
           "organizationName":"Studio","active":\(active == 7),"usageStatus":"unavailable"}
        ]}
        """.utf8)
    }
}
