import Foundation
import TDReviewCore
import Testing

/// The planted fixtures' format, without running `td-review` (§13.3, E96): every committed answer key
/// is well formed and falsifying, the catalogue covers the whole §7.7 table, and the two agree.
@Suite("Planted fixtures: answer-key format and catalogue (§13.3, E96)")
struct PlantedFixtureFormatTests {
    /// Every directory under `docs/conformance/planted`, sorted.
    static func fixtureDirectoryNames() -> [String] {
        let root = PlantedFixture.root
        let names = (try? FileManager.default.contentsOfDirectory(atPath: root.path)) ?? []
        return names.sorted().filter { name in
            var isDirectory: ObjCBool = false
            let path = root.appendingPathComponent(name).path
            return FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory) && isDirectory.boolValue
        }
    }

    @Test("Every fixture directory has a well-formed, falsifying expect.json", arguments: fixtureDirectoryNames())
    func fixtureFormat(_ name: String) {
        let problems = PlantedFixtureLint.problems(PlantedFixture.root.appendingPathComponent(name, isDirectory: true))
        #expect(problems.isEmpty, "\(name):\n\(problems.joined(separator: "\n"))")
    }

    @Test("At least the three M0 example fixtures are committed and parse")
    func examplesPresent() {
        let ids = PlantedFixture.all().map(\.id)
        #expect(ids.contains("n1-new-test-file"))
        #expect(ids.contains("sw9-test-declaration-only"))
        #expect(ids.contains("pbt-throw-dropped"))
        #expect(ids == ids.sorted())
    }

    @Test("The catalogue gives every §7.7 rule a fixture or a stated reason; M1-disabled rules only a reason")
    func catalogueCoversTheTable() throws {
        let catalogue = try PlantedCatalogue.load()
        let fixtured = Set(catalogue.entries.flatMap(\.rules))
        let excluded = Set(catalogue.notFixtures.flatMap { $0.rules ?? [] })
        for rule in RuleID.tableRules.map(\.rawValue) {
            #expect(fixtured.contains(rule) || excluded.contains(rule), "\(rule) has no fixture and no reason")
            if PlantedFixtureLint.isDisabledInM1(rule) {
                #expect(!fixtured.contains(rule), "\(rule) is disabled in M1 but has a fixture")
            }
        }
        let known = PlantedFixtureLint.ruleIDs
        for rule in fixtured.union(excluded).sorted() {
            #expect(known.contains(rule), "unknown rule \(rule)")
        }
        for exclusion in catalogue.notFixtures {
            #expect(PlantedCatalogueExclusion.statuses.contains(exclusion.status), "\(exclusion.status)")
            #expect(!(exclusion.rules ?? []).isEmpty || !(exclusion.items ?? []).isEmpty)
        }
    }

    @Test("The catalogue is grouped by family in order, ids are unique, and texts pass the deny list")
    func catalogueShape() throws {
        let catalogue = try PlantedCatalogue.load()
        #expect(catalogue.format == 1)
        #expect(catalogue.families.map(\.family) == PlantedCatalogue.familyOrder)
        let ids = catalogue.entries.map(\.id)
        #expect(Set(ids).count == ids.count, "repeated ids")
        let tableRules = Set(RuleID.tableRules.map(\.rawValue))
        for entry in catalogue.entries {
            #expect(PlantedCatalogueEntry.statuses.contains(entry.status), "\(entry.id): \(entry.status)")
            #expect(!entry.rules.isEmpty && entry.rules.allSatisfy(tableRules.contains), "\(entry.id): \(entry.rules)")
            #expect(!entry.plantedRows.isEmpty && !entry.controlRows.isEmpty, "\(entry.id) names no rows")
            for gate in entry.gates ?? [] {
                #expect(PlantedExpectation.gateNames.contains(gate), "\(entry.id): gate \(gate)")
            }
            let prose = [entry.planted, entry.control, entry.note ?? ""] + entry.plantedRows + entry.controlRows
                + (entry.knownGaps ?? [])
            #expect(prose.flatMap(DenyList.violations).isEmpty, "\(entry.id): deny-listed phrase (FI-9)")
        }
        #expect(DenyList.violations(in: catalogue.about).isEmpty)
    }

    @Test("Implemented catalogue entries and committed fixtures are the same set, with the same family and rules")
    func catalogueMatchesFixtures() throws {
        let catalogue = try PlantedCatalogue.load()
        let entries = Dictionary(catalogue.families.flatMap { family in
            family.fixtures.map { ($0.id, (family.family, $0)) }
        }) { first, _ in first }
        let fixtures = PlantedFixture.all()
        let implemented = catalogue.entries.filter { $0.status == "implemented" }.map(\.id).sorted()
        #expect(implemented == fixtures.map(\.id))
        for fixture in fixtures {
            let entry = try #require(entries[fixture.id], "\(fixture.id) is not in the catalogue")
            #expect(entry.0 == fixture.expectation.family, "\(fixture.id): family")
            #expect(Set(entry.1.rules) == Set(fixture.expectation.rules), "\(fixture.id): rules")
            #expect(Set(entry.1.gates ?? []) == Set(fixture.expectation.gates ?? []), "\(fixture.id): gates")
            let gaps = fixture.expectation.variants.filter { $0.knownGap != nil }.count
            #expect((entry.1.knownGaps ?? []).count == gaps, "\(fixture.id): known gaps")
        }
    }
}
