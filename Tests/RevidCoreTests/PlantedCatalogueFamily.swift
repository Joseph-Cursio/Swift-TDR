/// One family of the planted catalogue: `U`, `N`, `M`, `S`, `X`, `other` or `property` (E96).
struct PlantedCatalogueFamily: Decodable, Sendable {
    var family: String
    var fixtures: [PlantedCatalogueEntry]
}
