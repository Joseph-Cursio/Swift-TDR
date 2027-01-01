import Foundation

/// `docs/conformance/planted/catalogue.json` (§13.3, E96): the complete planted fixture list,
/// committed before any run (§13.1), grouped by family, with the rules no fixture can reach.
struct PlantedCatalogue: Decodable, Sendable {
    var format: Int
    var about: String
    var families: [PlantedCatalogueFamily]
    var notFixtures: [PlantedCatalogueExclusion]

    /// The family order the catalogue keeps.
    static let familyOrder = ["U", "N", "M", "S", "X", "other", "property"]

    var entries: [PlantedCatalogueEntry] {
        families.flatMap(\.fixtures)
    }

    static func load() throws -> Self {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let data = try Data(contentsOf: PlantedFixture.root.appendingPathComponent("catalogue.json"))
        return try decoder.decode(Self.self, from: data)
    }
}
