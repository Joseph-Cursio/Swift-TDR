/// CF-2, E128: the headline's line on the listed tests whose finding would be suspicious or above. The list turns that
/// finding into a note, which can be folded away, and the reader may not know what is on the list.
enum KnownFlakyRenderer {
    /// At most this many tests are named; `--all` and the JSON have every one.
    static let cap = 3

    /// `2 tests on the known-flaky list would otherwise be suspicious or above: LedgerTests/a() (U2 Regression),
    /// LedgerTests/b() (U2 Regression) · passing or failing alike in all 3 runs`; `nil` when there is none. `name`
    /// spells a test's key, as in ``HeadFailuresRenderer``.
    static func line(_ outcome: KnownFlakyOutcome, name: (String) -> String) -> String? {
        let tests = outcome.quieted
        guard !tests.isEmpty else {
            return nil
        }
        let names = tests.prefix(cap).map { "\(name($0.key.description)) (\($0.finding))" }.joined(separator: ", ")
        return (tests.count == 1 ? "1 test" : "\(tests.count) tests")
            + " on the known-flaky list would otherwise be suspicious or above: " + names
            + (tests.count > cap ? " +\(tests.count - cap) more" : "") + steadiness(tests)
    }

    /// Whether the results behind the findings came out alike each time: passing or failing, as EX-5 compares them.
    /// Nothing when one of them wasn't repeated, or a run gave no result.
    private static func steadiness(_ tests: [KnownFlakyOutcome.QuietedTest]) -> String {
        guard let fewest = tests.map(\.fewestRuns).min(), let most = tests.map(\.mostRuns).max(), fewest > 1 else {
            return ""
        }
        return " · passing or failing alike in "
            + (fewest == most ? "all \(fewest) runs" : "each of \(fewest) runs or more")
    }
}
