/// E126: the headline's line on the tests that fail on the new code. It states a fact and judges nothing, and there is
/// none when no test fails: that TD-Review saw no failure doesn't mean that every test ran.
enum HeadFailuresRenderer {
    /// At most this many tests are named; `--all` and the JSON have every one.
    static let cap = 3

    /// `3 tests fail on the new code: LedgerTests/a(), LedgerTests/b() · 1 failed on the old code too`. `name` spells a
    /// test's key, which is repository text (NFR-14): a code span in the comment, quoted in the terminal (D22).
    static func line(_ failures: HeadFailures, name: (String) -> String) -> String? {
        guard failures.total >= 1 else {
            return nil
        }
        var line = failures.total == 1 ? "1 test fails on the new code" : "\(failures.total) tests fail on the new code"
        if !failures.new.isEmpty {
            line += ": " + failures.new.prefix(cap).map { name($0.description) }.joined(separator: ", ")
            line += failures.new.count > cap ? " +\(failures.new.count - cap) more" : ""
        }
        return line + (failures.before > 0 ? " · \(failures.before) failed on the old code too" : "")
    }
}
