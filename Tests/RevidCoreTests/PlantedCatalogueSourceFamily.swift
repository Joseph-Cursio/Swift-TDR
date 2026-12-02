/// One family in `docs/conformance/planted/catalogue-source.json` (E96): its README heading and its
/// fixtures in catalogue order.
struct PlantedCatalogueSourceFamily: Decodable, Sendable {
    var family: String
    /// The README's heading for the family's table.
    var title: String
    var fixtures: [PlantedCatalogueSourceItem]
}
