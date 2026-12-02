/// Rules or items the planted catalogue gives no fixture, and why (E96): disabled in M1 or for
/// XCTest rows (`expected-disabled`), or out of this build's reach (`unreachable`).
struct PlantedCatalogueExclusion: Decodable, Sendable {
    var rules: [String]?
    var items: [String]?
    var status: String
    var scope: String?
    var reason: String

    static let statuses: Set<String> = ["expected-disabled", "unreachable"]
}
