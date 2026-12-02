/// One fixture in `docs/conformance/planted/catalogue-source.json` (E96): what the catalogue and the
/// README hold that its `expect.json` cannot. A committed fixture's entry is generated from its key;
/// a fixture listed before it is built gives its whole entry here, with status `planned`.
struct PlantedCatalogueSourceItem: Decodable, Sendable {
    var id: String
    /// The catalogue entry's `note`.
    var note: String?
    /// The README table's Planted and Control cells: one short phrase each.
    var readmePlanted: String
    var readmeControl: String
    /// A planned fixture's whole catalogue entry; absent for a committed fixture.
    var planned: PlantedCatalogueEntry?
}
