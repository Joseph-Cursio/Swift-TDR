import TDReviewCore

/// One row of a planted fixture's answer key (§13.3, E96): the test it names and what its verdict
/// must, and must not, show. Every field but `test` is optional; an absent field is not checked.
struct PlantedRowExpectation: Decodable, Sendable {
    /// `Module/Suite/name()`: the row's module, suite path and name, joined by `/`.
    var test: String
    /// The change class as RP-5 spells it (`new`, `support-affected`, …).
    var `class`: String?
    /// FI-1's primary rule (or `gate`).
    var primary: String?
    /// The primary's level as RP-5 spells it.
    var level: String?
    /// Arm → cell label; a trailing `*` matches the label's prefix.
    var cells: [String: String]?
    /// Rules that must be among the row's findings (every matched rule is recorded, E36).
    var fires: [String]?
    /// Rules that must not be among the row's findings.
    var mustNotFire: [String]?
    /// Row flags (§11.2) the row must carry.
    var flags: [String]?
    /// Substrings each of which some annotation of the verdict or of one of its findings must
    /// contain (for example E40's `S4 excluded: randomised inputs`, or TQ-2's checks).
    var annotations: [String]?
    /// Substrings no annotation of the verdict or of its findings may contain (an absence check,
    /// for example TQ-2's `fixed-seed-committed` on a control).
    var absentAnnotations: [String]?
    /// The assertion direction the row facts must record (CL-3, SW-16): `stricter`, `looser`,
    /// `changed`, `unknown`, `equivalent`, SW-16b's `budget-reduced` or `looser (domain)`, or
    /// `none` for a row with no direction.
    var direction: String?
    /// Substrings each of which some finding's `why_benign` must contain (FI-6).
    var whyBenign: [String]?
    /// Substrings each of which some finding's escalation must contain (WL-1's raises: N3, X2, X3).
    var escalation: [String]?
    /// `swift-testing` or `xctest`; an `xctest` row may not expect U6, U7, U9, U10, N5, N6, N7 or X5 (§12.10).
    var framework: String?

    /// Every key the format allows on a row (the validator rejects others, so a typo is never
    /// silently ignored).
    static let keys: Set<String> = [
        "test", "class", "primary", "level", "cells", "fires", "must_not_fire", "flags", "annotations",
        "absent_annotations", "direction", "why_benign", "escalation", "framework",
    ]

    /// The values `direction` may take: CL-3's directions, SW-16b's two `looser` kinds and `none`.
    static let directions: Set<String> = Set(AssertionDirection.allCases.map(\.rawValue))
        .union(["budget-reduced", "looser (domain)", "none"])

    /// Every rule ID the row names, for the validator.
    var namedRules: [String] {
        (primary.map { [$0] } ?? []) + (fires ?? []) + (mustNotFire ?? [])
    }

    /// Rules the row expects to fire: the primary and `fires`.
    var expectedToFire: [String] {
        (primary.map { [$0] } ?? []) + (fires ?? [])
    }
}
