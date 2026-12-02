import Foundation

/// `docs/conformance/planted/catalogue-source.json` (E96): the hand-written part of the planted
/// catalogue, which the fixtures' `expect.json` files cannot hold: the catalogue's `about`, the
/// family and fixture order, notes, planned entries, the rules no fixture can reach, and the
/// README table's short phrases. ``PlantedCatalogueGenerator`` joins it with the keys.
struct PlantedCatalogueSource: Decodable, Sendable {
    var format: Int
    var about: String
    var families: [PlantedCatalogueSourceFamily]
    var notFixtures: [PlantedCatalogueExclusion]

    static let path = PlantedFixture.root.appendingPathComponent("catalogue-source.json")

    static func load() throws -> Self {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try decoder.decode(Self.self, from: Data(contentsOf: path))
    }
}
