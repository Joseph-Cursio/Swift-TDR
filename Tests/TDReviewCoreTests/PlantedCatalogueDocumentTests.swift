import Foundation
import TDReviewCore
import Testing

/// E96: the committed `catalogue.json` and the README's fixture tables are what
/// ``PlantedCatalogueGenerator`` makes from the fixtures' keys and `catalogue-source.json`, byte for
/// byte. `TD_REVIEW_WRITE_PLANTED=1 swift test --filter PlantedCatalogue` rewrites both.
@Suite("Planted catalogue: generated from the keys and catalogue-source.json (E96)")
struct PlantedCatalogueDocumentTests {
    private static let write = ProcessInfo.processInfo.environment["TD_REVIEW_WRITE_PLANTED"] == "1"
    private static let catalogue = PlantedFixture.root.appendingPathComponent("catalogue.json")
    private static let readme = PlantedFixture.root.appendingPathComponent("README.md")

    private static let stale = "TD_REVIEW_WRITE_PLANTED=1 swift test --filter PlantedCatalogue"

    @Test("catalogue.json is current (rewrite with TD_REVIEW_WRITE_PLANTED=1 swift test --filter PlantedCatalogue)")
    func catalogueCurrent() throws {
        let source = try PlantedCatalogueSource.load()
        let text = try PlantedCatalogueGenerator.catalogue(source, fixtures: PlantedFixture.all())
        if Self.write {
            try Data(text.utf8).write(to: Self.catalogue)
        }
        let committed = try String(contentsOf: Self.catalogue, encoding: .utf8)
        #expect(committed == text, "catalogue.json is stale: \(Self.stale)")
    }

    @Test("README.md's fixture tables are current (rewrite with TD_REVIEW_WRITE_PLANTED=1)")
    func readmeCurrent() throws {
        let source = try PlantedCatalogueSource.load()
        let block = try PlantedCatalogueGenerator.readmeBlock(source, fixtures: PlantedFixture.all())
        let text = try PlantedCatalogueGenerator.readme(
            String(contentsOf: Self.readme, encoding: .utf8), replacingBlockWith: block
        )
        if Self.write {
            try Data(text.utf8).write(to: Self.readme)
        }
        let committed = try String(contentsOf: Self.readme, encoding: .utf8)
        #expect(committed == text, "README.md's tables are stale: \(Self.stale)")
    }

    @Test("Every committed fixture is listed once, under its family, and the README phrases pass the deny list")
    func sourceShape() throws {
        let source = try PlantedCatalogueSource.load()
        #expect(source.families.map(\.family) == PlantedCatalogue.familyOrder)
        _ = try PlantedCatalogueGenerator.families(source, fixtures: PlantedFixture.all())
        for item in source.families.flatMap(\.fixtures) {
            let prose = [item.readmePlanted, item.readmeControl, item.note ?? ""]
            #expect(prose.flatMap(DenyList.violations).isEmpty, "\(item.id): deny-listed phrase (FI-9)")
            #expect(!prose.contains { $0.contains("|") }, "\(item.id): a README phrase holds a table bar")
        }
    }

    @Test("The JSON writer escapes like the committed catalogue: quotes, backslashes, controls; Unicode as is")
    func jsonWriter() {
        let value = PlantedJSON.object([
            ("a", .strings(["§ \"q\" \\ \n \u{01}"])), ("b", .array([])), ("c", .object([])), ("d", .int(1)),
        ])
        #expect(value.document == """
            {
              "a": [
                "§ \\"q\\" \\\\ \\n \\u0001"
              ],
              "b": [],
              "c": {},
              "d": 1
            }

            """)
    }
}
