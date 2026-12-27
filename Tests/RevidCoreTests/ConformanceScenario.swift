import Foundation

/// One table row of `docs/conformance-spec.md` (§11.4), which is the spec's only source.
struct ConformanceScenario: Sendable, CustomStringConvertible {
    /// The `##` heading above the row.
    var section: String
    /// The cells, trimmed, with backticks removed.
    var cells: [String]

    /// The rule, class, outcome or flag.
    var subject: String { cells[0].replacingOccurrences(of: ", quiet", with: "") }
    var isQuiet: Bool { cells[0].hasSuffix(", quiet") }
    /// The last column: a fixture, or why there is none.
    var swift: String { cells.last ?? "" }
    /// `<fixture>/<variant>`, or nil when the row says there is no fixture.
    var fixture: String? { swift.contains(":") ? nil : swift }
    var description: String { "\(cells[0]) (\(swift))" }

    static let document = PlantedFixture.root
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .appendingPathComponent("conformance-spec.md")

    /// Every table row under `section`, header rows left out.
    static func all(in heading: String) throws -> [Self] {
        var current = ""
        var rows: [Self] = []
        for line in try String(contentsOf: document, encoding: .utf8).split(separator: "\n") {
            if line.hasPrefix("## ") { current = String(line.dropFirst(3)) }
            guard line.hasPrefix("| "), current == heading else { continue }
            let columns = line.split(separator: "|").map {
                $0.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "`", with: "")
            }
            if !["Scenario", "Class", "Outcome", "Flag"].contains(columns[0]) {
                rows.append(Self(section: current, cells: columns))
            }
        }
        return rows
    }

    /// The committed variant the row names, or nil when there is none by that name.
    func variant() throws -> PlantedVariant? {
        guard let parts = fixture?.split(separator: "/"), parts.count == 2 else { return nil }
        let planted = try PlantedFixture(directory: PlantedFixture.root.appendingPathComponent(String(parts[0])))
        return planted.expectation.variants.first { $0.name == parts[1] }
    }
}
