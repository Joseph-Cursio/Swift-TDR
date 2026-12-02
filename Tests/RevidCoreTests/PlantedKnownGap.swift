/// A planted variant whose answer key states the PRD's behaviour where this build does not yet
/// produce it (E96): the harness still runs it and expects exactly the listed mismatches as a known
/// issue. Every other line of the key is checked as usual, a listed mismatch that stops occurring
/// is a failure, and the test fails the day the build matches so the gap is dropped from the key.
struct PlantedKnownGap: Decodable, Sendable {
    /// The requirement not built (for example `SW-16b`, gated on VA-9).
    var requirement: String
    /// Why this build differs from the key.
    var reason: String
    /// The `PlantedCheck` problem lines the gap excuses, verbatim; nothing else is excused.
    var mismatches: [String]

    static let keys: Set<String> = ["requirement", "reason", "mismatches"]
}
