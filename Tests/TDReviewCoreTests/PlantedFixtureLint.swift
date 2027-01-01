import Foundation
import TDReviewCore

/// The format checks every committed planted fixture must pass (§13.3, E96), without running
/// `td-review`: the answer key parses with no unknown key, names only rules the §7.7 table has, never
/// expects a rule M1 disables (or one XCTest rows lose), and is falsifying: each rule it targets
/// fires in one variant and is forbidden in another.
enum PlantedFixtureLint {
    /// The rules XCTest rows lose under SwiftPM (§12.10, E40): those needing skips, expected
    /// failures or XPASS.
    static let xctestDisabled: Set<String> = Set(
        [Requirement.reportsSkipped, .reportsExpectedFailure, .reportsXPass]
            .flatMap { RuleTableValidator.capabilityRules[$0] ?? [] }
            .map(\.rawValue)
    )

    /// Rule IDs an answer key may name: the table's rules, `gate` and `known-flaky`.
    static let ruleIDs = Set(RuleID.allCases.map(\.rawValue))

    /// Whether M1 leaves `rule` unevaluated in every run (C1a, C1b, C5; E50).
    static func isDisabledInM1(_ rule: String) -> Bool {
        RuleID(rawValue: rule).map { RuleDocument.status($0).hasPrefix("disabled") } ?? false
    }

    /// Every problem with the fixture at `directory`, one line each.
    static func problems(_ directory: URL) -> [String] {
        let keyFile = directory.appendingPathComponent("expect.json")
        guard let data = try? Data(contentsOf: keyFile) else {
            return ["no expect.json"]
        }
        var problems = unknownKeys(data)
        let expectation: PlantedExpectation
        do {
            expectation = try PlantedExpectation.decode(data)
        } catch {
            return problems + ["expect.json does not decode: \(error)"]
        }
        problems += header(expectation, id: directory.lastPathComponent)
        problems += layout(expectation, directory)
        problems += expectation.variants.flatMap(rules)
        problems += falsifying(expectation)
        problems += texts(expectation)
        return problems
    }

    private static func header(_ key: PlantedExpectation, id: String) -> [String] {
        var problems: [String] = []
        if key.format != 1 { problems.append("format \(key.format), expected 1") }
        if key.id != id { problems.append("id \(key.id) is not the directory name \(id)") }
        if !PlantedExpectation.families.contains(key.family) { problems.append("unknown family \(key.family)") }
        for gate in key.gates ?? [] where !PlantedExpectation.gateNames.contains(gate) {
            problems.append("unknown gate \(gate)")
        }
        if key.rules.isEmpty { problems.append("names no rule it falsifies") }
        let tableRules = Set(RuleID.tableRules.map(\.rawValue))
        for rule in key.rules where !tableRules.contains(rule) {
            problems.append("\(rule) is not a §7.7 rule")
        }
        return problems
    }

    /// Variant names unique, one `planted` and one `control` at least, every variant directory
    /// present with a tree in it, and no directory the key does not name.
    private static func layout(_ key: PlantedExpectation, _ directory: URL) -> [String] {
        var problems: [String] = []
        let names = key.variants.map(\.name)
        if Set(names).count != names.count { problems.append("variant names repeat") }
        let roles = Set(key.variants.map(\.role))
        if !roles.contains("planted") || !roles.contains("control") {
            problems.append("needs a planted and a control variant")
        }
        for variant in key.variants {
            if !PlantedVariant.roles.contains(variant.role) {
                problems.append("\(variant.name): unknown role \(variant.role)")
            }
            let variantDirectory = directory.appendingPathComponent(variant.name)
            let trees = ["base", "head"].map { variantDirectory.appendingPathComponent($0) }
            if trees.allSatisfy({ PlantedFixture.files(in: $0).isEmpty }), (variant.deleteAtHead ?? []).isEmpty {
                problems.append("\(variant.name): no base or head overlay and nothing deleted")
            }
        }
        if PlantedFixture.files(in: directory.appendingPathComponent("base")).isEmpty {
            problems.append("empty base tree")
        }
        let entries = (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []
        let allowed = Set(names + ["base", "expect.json", ".DS_Store"])
        for entry in entries.sorted() where !allowed.contains(entry) {
            problems.append("\(entry) is not base/, expect.json or a variant directory")
        }
        return problems
    }

    private static func rules(_ variant: PlantedVariant) -> [String] {
        var problems: [String] = []
        if let gap = variant.knownGap, gap.mismatches.isEmpty {
            problems.append("\(variant.name): known_gap lists no mismatch, so it would excuse nothing")
        }
        for rule in variant.namedRules where !ruleIDs.contains(rule) {
            problems.append("\(variant.name): unknown rule \(rule)")
        }
        for rule in variant.expectedToFire.sorted() where isDisabledInM1(rule) {
            problems.append("\(variant.name): expects \(rule), which M1 disables; list it under disabled")
        }
        for row in variant.rows {
            if row.test.split(separator: "/").count < 2 {
                problems.append("\(variant.name): row \(row.test) is not Module/name()")
            }
            for arm in (row.cells ?? [:]).keys.sorted() where Arm(rawValue: arm) == nil {
                problems.append("\(variant.name): \(row.test): unknown arm \(arm)")
            }
            if let direction = row.direction, !PlantedRowExpectation.directions.contains(direction) {
                problems.append("\(variant.name): \(row.test): unknown direction \(direction)")
            }
            if row.framework == "xctest" {
                for rule in row.expectedToFire where xctestDisabled.contains(rule) {
                    problems.append("\(variant.name): \(row.test) expects \(rule), disabled for XCTest rows")
                }
            }
        }
        return problems
    }

    /// Each targeted rule fires in some variant and is forbidden in another, or, for a rule whose
    /// level escalates (N3, X2, X3), is primary at two different levels across variants: the
    /// control is what makes the fixture falsifying (§13.1).
    private static func falsifying(_ key: PlantedExpectation) -> [String] {
        key.rules.compactMap { rule in
            let fires = key.variants.contains { $0.expectedToFire.contains(rule) }
            let forbidden = key.variants.contains { $0.forbidden.contains(rule) }
            let levels = Set(key.variants.flatMap { variant in
                variant.rows.filter { $0.primary == rule }.compactMap(\.level)
            })
            return fires && (forbidden || levels.count > 1)
                ? nil : "\(rule): needs one variant that fires it and one that forbids it (or another level)"
        }
    }

    /// FI-9: the key's prose passes the deny list, like every output string.
    private static func texts(_ key: PlantedExpectation) -> [String] {
        let prose = [key.summary] + key.variants.map(\.describe) + key.variants.compactMap(\.knownGap?.reason)
        return prose.flatMap(DenyList.violations).map { "deny-listed phrase \"\($0)\" (FI-9)" }
    }

    /// Keys the format does not define, at every level.
    private static func unknownKeys(_ data: Data) -> [String] {
        guard let top = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return []
        }
        var problems = extra(top, PlantedExpectation.keys, at: "expect.json")
        for variant in top["variants"] as? [[String: Any]] ?? [] {
            let name = variant["name"] as? String ?? "?"
            problems += extra(variant, PlantedVariant.keys, at: name)
            if let gap = variant["known_gap"] as? [String: Any] {
                problems += extra(gap, PlantedKnownGap.keys, at: "\(name).known_gap")
            }
            for row in variant["rows"] as? [[String: Any]] ?? [] {
                problems += extra(row, PlantedRowExpectation.keys, at: "\(name).\(row["test"] as? String ?? "?")")
            }
        }
        return problems
    }

    private static func extra(_ object: [String: Any], _ keys: Set<String>, at place: String) -> [String] {
        object.keys.sorted().filter { !keys.contains($0) }.map { "\(place): unknown key \($0)" }
    }
}
