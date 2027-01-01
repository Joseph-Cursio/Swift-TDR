/// One run of a planted fixture (§13.3, E96): the base tree plus `<name>/base/`, then
/// `<name>/head/` and `deleteAtHead`, and the expectations on `td-review pr`'s JSON for that pair.
struct PlantedVariant: Decodable, Sendable {
    /// The variant's directory name inside the fixture.
    var name: String
    /// `planted` (the defect is in) or `control` (the defect is removed; the rule must not fire).
    var role: String
    /// What the variant plants, or what its control changes.
    var describe: String
    /// Paths removed from the tree at head.
    var deleteAtHead: [String]?
    /// The exact number of rows, when given.
    var rowCount: Int?
    var rows: [PlantedRowExpectation]
    /// Run-level rules (C2, C3, C4, CR1) that must be among the run findings.
    var runFires: [String]?
    /// Rules that no row and no run finding may carry.
    var mustNotFire: [String]?
    /// Substrings each of which some header disclosure must contain.
    var disclosures: [String]?
    /// Substrings no header disclosure may contain (an absence check, for example §12.10's
    /// first-library line on a control).
    var absentDisclosures: [String]?
    /// Rules the header must list as disabled (RP-1, NO-4).
    var disabled: [String]?
    var knownGap: PlantedKnownGap?

    static let roles: Set<String> = ["planted", "control"]

    static let keys: Set<String> = [
        "name", "role", "describe", "delete_at_head", "row_count", "rows", "run_fires", "must_not_fire",
        "disclosures", "absent_disclosures", "disabled", "known_gap",
    ]

    /// Every rule ID the variant names, for the validator.
    var namedRules: [String] {
        rows.flatMap(\.namedRules) + (runFires ?? []) + (mustNotFire ?? []) + (disabled ?? [])
    }

    /// Rules the variant expects to fire on some row or as a run finding.
    var expectedToFire: Set<String> {
        Set(rows.flatMap(\.expectedToFire) + (runFires ?? []))
    }

    /// Rules the variant forbids anywhere, or on some row.
    var forbidden: Set<String> {
        Set((mustNotFire ?? []) + rows.flatMap { $0.mustNotFire ?? [] })
    }
}
