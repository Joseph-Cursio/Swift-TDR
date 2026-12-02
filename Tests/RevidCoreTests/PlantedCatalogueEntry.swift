/// One fixture of the planted catalogue (§13.3, E96): what it plants, what its control changes and
/// the rows each is expected to show, in prose generated from the fixture's `expect.json`, which is
/// the checked key.
struct PlantedCatalogueEntry: Decodable, Sendable {
    var id: String
    var rules: [String]
    /// `implemented` (the fixture directory exists) or `planned`.
    var status: String
    var requirements: [String]?
    var gates: [String]?
    var planted: String
    var control: String
    var variants: [String]?
    var plantedRows: [String]
    var controlRows: [String]
    /// Per variant with a known gap: `variant (requirement): reason`, copied from the key, which
    /// also lists the exact mismatches the harness expects.
    var knownGaps: [String]?
    var note: String?

    static let statuses: Set<String> = ["implemented", "planned"]
}
