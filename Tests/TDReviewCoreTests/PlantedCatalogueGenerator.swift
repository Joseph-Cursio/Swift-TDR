import Foundation

/// E96: `docs/conformance/planted/catalogue.json` and the README's fixture tables, generated from
/// the committed fixtures' `expect.json` (the checked keys) and `catalogue-source.json` (what a key
/// cannot hold), so neither can drift from what the harness checks. `PlantedCatalogueDocumentTests`
/// compares both with the committed files; `TD_REVIEW_WRITE_PLANTED=1` rewrites them.
enum PlantedCatalogueGenerator {
    /// The README's generated block lies between these two lines.
    static let readmeBegin = "<!-- generated: TD_REVIEW_WRITE_PLANTED=1 swift test --filter PlantedCatalogue -->"
    static let readmeEnd = "<!-- end of generated tables -->"

    struct Failure: Error, CustomStringConvertible {
        var description: String
    }

    /// The catalogue's entries by family, in the source's order.
    static func families(
        _ source: PlantedCatalogueSource, fixtures: [PlantedFixture]
    ) throws -> [(family: PlantedCatalogueSourceFamily, entries: [PlantedCatalogueEntry])] {
        let keys = Dictionary(fixtures.map { ($0.id, $0.expectation) }) { first, _ in first }
        let listed = source.families.flatMap(\.fixtures).map(\.id)
        guard Set(listed).count == listed.count else {
            throw Failure(description: "catalogue-source.json lists a fixture twice")
        }
        let unlisted = Set(keys.keys).subtracting(listed).sorted()
        guard unlisted.isEmpty else {
            throw Failure(description: "catalogue-source.json does not list \(unlisted.joined(separator: ", "))")
        }
        return try source.families.map { family in
            let entries = try family.fixtures.map { item in
                try entry(item, key: keys[item.id], family: family.family)
            }
            return (family, entries)
        }
    }

    /// `catalogue.json`'s text.
    static func catalogue(_ source: PlantedCatalogueSource, fixtures: [PlantedFixture]) throws -> String {
        let families = try families(source, fixtures: fixtures)
        let document = PlantedJSON.object([
            ("format", .int(source.format)),
            ("about", .string(source.about)),
            ("families", .array(families.map { family, entries in
                .object([("family", .string(family.family)), ("fixtures", .array(entries.map(json)))])
            })),
            ("not_fixtures", .array(source.notFixtures.map(json))),
        ])
        return document.document
    }

    /// The README's generated block (without its marker lines): the counts, then one table per family.
    static func readmeBlock(_ source: PlantedCatalogueSource, fixtures: [PlantedFixture]) throws -> String {
        let families = try families(source, fixtures: fixtures)
        let keys = Dictionary(fixtures.map { ($0.id, $0.expectation) }) { first, _ in first }
        let variants = { (entries: [PlantedCatalogueEntry]) in
            entries.compactMap { keys[$0.id]?.variants.count }.reduce(0, +)
        }
        let all = families.flatMap(\.entries)
        let planned = all.filter { $0.status == "planned" }.count
        let state = planned == 0 ? "all committed" : "\(all.count - planned) committed and \(planned) planned"
        let perFamily = families.map { family, entries in
            let network = !entries.isEmpty && entries.allSatisfy { ($0.gates ?? []).contains("network") }
            let gated = network ? " (\(variants(entries)) variants, network gate)" : ""
            return "\(family.family) \(entries.count)" + gated
        }
        let counts = perFamily.dropLast().joined(separator: ", ") + (perFamily.count > 1 ? " and " : "")
            + (perFamily.last ?? "")
        var lines = ["The catalogue has \(all.count) fixtures (\(variants(all)) variants), \(state): \(counts)."]
        for (family, entries) in families {
            lines += ["", "### \(family.title)", ""]
            lines += ["| Fixture | Rules | Planted | Control | Status |", "|---|---|---|---|---|"]
            for (item, entry) in zip(family.fixtures, entries) {
                let status = entry.status == "planned" ? "planned" : status(keys[entry.id])
                lines.append("| `\(entry.id)` | \(entry.rules.joined(separator: ", ")) | \(item.readmePlanted) | "
                    + "\(item.readmeControl) | \(status) |")
            }
        }
        return lines.joined(separator: "\n") + "\n"
    }

    /// `readme` with its generated block replaced by `block`.
    static func readme(_ readme: String, replacingBlockWith block: String) throws -> String {
        guard let begin = readme.range(of: readmeBegin + "\n"),
              let end = readme.range(of: readmeEnd, range: begin.upperBound ..< readme.endIndex) else {
            throw Failure(description: "README.md has no generated block between \(readmeBegin) and \(readmeEnd)")
        }
        return String(readme[..<begin.upperBound]) + block + String(readme[end.lowerBound...])
    }

    /// `matches` when no variant carries a known gap; otherwise the variants and requirements.
    private static func status(_ key: PlantedExpectation?) -> String {
        let gaps = (key?.variants ?? []).compactMap { variant in
            variant.knownGap.map { "\(variant.name): \($0.requirement)" }
        }
        return gaps.isEmpty ? "matches" : "known gap (\(gaps.joined(separator: "; ")))"
    }

    // MARK: Entries

    private static func entry(
        _ item: PlantedCatalogueSourceItem, key: PlantedExpectation?, family: String
    ) throws -> PlantedCatalogueEntry {
        if let planned = item.planned {
            guard key == nil, planned.id == item.id, planned.status == "planned" else {
                throw Failure(description: "\(item.id): a planned entry needs status planned and no fixture directory")
            }
            return planned
        }
        guard let key else {
            throw Failure(description: "\(item.id) has no fixture directory and no planned entry")
        }
        guard key.family == family else {
            throw Failure(description: "\(item.id) is family \(key.family), listed under \(family)")
        }
        let names = key.variants.map(\.name)
        let plain = names == ["planted", "control"]
        func side(_ role: String) -> (prose: String, rows: [String]) {
            let chosen = key.variants.filter { $0.role == role }
            if chosen.count == 1, plain {
                return (chosen[0].describe, rows(chosen[0], prefix: ""))
            }
            return (
                chosen.map { "\($0.name): \($0.describe)" }.joined(separator: " "),
                chosen.flatMap { rows($0, prefix: "\($0.name) · ") }
            )
        }
        let (planted, control) = (side("planted"), side("control"))
        let gaps = key.variants.compactMap { variant in
            variant.knownGap.map { "\(variant.name) (\($0.requirement)): \($0.reason)" }
        }
        return PlantedCatalogueEntry(
            id: key.id,
            rules: key.rules,
            status: "implemented",
            requirements: nonEmpty(key.requirements),
            gates: nonEmpty(key.gates),
            planted: planted.prose,
            control: control.prose,
            variants: plain ? nil : names,
            plantedRows: planted.rows,
            controlRows: control.rows,
            knownGaps: nonEmpty(gaps),
            note: item.note
        )
    }

    private static func rows(_ variant: PlantedVariant, prefix: String) -> [String] {
        var lines = variant.rows.map { prefix + rowText($0) }
        if let fires = nonEmpty(variant.runFires) {
            lines.append(prefix + "run: " + fires.joined(separator: ", "))
        }
        if let forbidden = nonEmpty(variant.mustNotFire) {
            lines.append(prefix + "must not fire anywhere: " + forbidden.joined(separator: ", "))
        }
        if let disabled = nonEmpty(variant.disabled) {
            lines.append(prefix + "disabled: " + disabled.joined(separator: ", "))
        }
        lines += (variant.absentDisclosures ?? []).map { prefix + "no disclosure containing '\($0)'" }
        return lines
    }

    /// One row of a key in prose: `test: class · primary level · cells · direction; extras`.
    private static func rowText(_ row: PlantedRowExpectation) -> String {
        let verdict = [row.primary, row.level].compactMap(\.self).filter { !$0.isEmpty }.joined(separator: " ")
        let cells = (row.cells ?? [:])
            .sorted { $0.key < $1.key }
            .map { "\($0.key) \($0.value)" }
            .joined(separator: ", ")
        let direction = row.direction.flatMap { $0.isEmpty ? nil : "direction \($0)" } ?? ""
        let parts = [row.class ?? "", verdict, cells, direction]
        let text = "\(row.test): " + parts.filter { !$0.isEmpty }.joined(separator: " · ")
        let listed: [(label: String, values: [String]?)] = [
            ("fires ", row.fires), ("must not fire ", row.mustNotFire), ("flags ", row.flags),
        ]
        let quoted: [(label: String, values: [String]?)] = [
            ("annotated ", row.annotations), ("not annotated ", row.absentAnnotations),
            ("escalation names ", row.escalation), ("why_benign mentions ", row.whyBenign),
        ]
        let shown = listed.compactMap { item in nonEmpty(item.values).map { item.label + $0.joined(separator: ", ") } }
            + quoted.compactMap { item in nonEmpty(item.values).map { item.label + $0.joined(separator: "; ") } }
        return text + (shown.isEmpty ? "" : "; " + shown.joined(separator: "; "))
    }

    private static func nonEmpty(_ values: [String]?) -> [String]? {
        guard let values, !values.isEmpty else {
            return nil
        }
        return values
    }

    // MARK: JSON

    private static func json(_ entry: PlantedCatalogueEntry) -> PlantedJSON {
        var members: [(key: String, value: PlantedJSON)] = [
            ("id", .string(entry.id)), ("rules", .strings(entry.rules)), ("status", .string(entry.status)),
        ]
        members += optional("requirements", entry.requirements) + optional("gates", entry.gates)
        members += [("planted", .string(entry.planted)), ("control", .string(entry.control))]
        members += optional("variants", entry.variants)
        members += [("planted_rows", .strings(entry.plantedRows)), ("control_rows", .strings(entry.controlRows))]
        members += optional("known_gaps", entry.knownGaps)
        members += entry.note.map { [("note", .string($0))] } ?? []
        return .object(members)
    }

    private static func json(_ exclusion: PlantedCatalogueExclusion) -> PlantedJSON {
        var members = optional("rules", exclusion.rules) + optional("items", exclusion.items)
        members.append(("status", .string(exclusion.status)))
        members += exclusion.scope.map { [("scope", .string($0))] } ?? []
        members.append(("reason", .string(exclusion.reason)))
        return .object(members)
    }

    private static func optional(_ key: String, _ values: [String]?) -> [(key: String, value: PlantedJSON)] {
        values.map { [(key, .strings($0))] } ?? []
    }
}
