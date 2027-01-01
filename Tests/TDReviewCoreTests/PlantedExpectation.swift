import Foundation

/// A planted fixture's `expect.json` (§13.3, E96): what it falsifies and, per variant, the answer
/// key `td-review pr --format json` is checked against.
struct PlantedExpectation: Decodable, Sendable {
    /// The format version; 1 is the only one.
    var format: Int
    /// The fixture's directory name.
    var id: String
    /// `U`, `N`, `M`, `S`, `X`, `other` or `property` (the catalogue's families).
    var family: String
    /// The §7.7 rules this fixture falsifies: for each, one variant fires it and another forbids it.
    var rules: [String]
    /// PRD requirements and sections the fixture exercises.
    var requirements: [String]?
    var summary: String
    /// Extra gates beyond `TD_REVIEW_E2E=1`: `network` needs `TD_REVIEW_NETWORK=1`.
    var gates: [String]?
    /// Extra `td-review pr` arguments (for example `--tier`, `1`).
    var arguments: [String]?
    var variants: [PlantedVariant]

    static let families: Set<String> = ["U", "N", "M", "S", "X", "other", "property"]
    static let gateNames: Set<String> = ["network"]

    static let keys: Set<String> = [
        "format", "id", "family", "rules", "requirements", "summary", "gates", "arguments", "variants",
    ]

    /// Whether the fixture needs the network (a pinned package resolved at build time).
    var needsNetwork: Bool {
        (gates ?? []).contains("network")
    }

    /// Decodes `data` with RP-5's snake_case keys.
    static func decode(_ data: Data) throws -> Self {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try decoder.decode(Self.self, from: data)
    }
}
