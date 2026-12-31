/// E127: a known issue that happens (XFAIL) means that the test passed, so it is compared as a pass.
extension MatrixRow {
    /// Whether the row's XFAIL cells read as passes: no cell its class reads is PASS or XPASS. A test that
    /// passes on one side without its known issue, and on another with it, says two things about the issue.
    var knownIssuePasses: Bool {
        ClassReads.readSet(changeClass).allSatisfy { outcome($0)?.group != .green }
    }

    /// `P` or `R` where `arm`'s cell can be compared with another cell of the row; `nil` otherwise.
    func comparedSymbol(_ arm: Arm) -> Character? {
        guard let outcome = outcome(arm) else {
            return nil
        }
        if outcome == .xfail {
            return knownIssuePasses ? "P" : nil
        }
        return outcome.isBehavioural ? outcome.ruleSymbol : nil
    }

    /// Whether the test at head reaches a known issue on the new code that its run on the old code didn't show, so
    /// the pull request may have brought in what the test files away. R01 and R11 run the same test text, so their
    /// issues are told apart by where they happened. A run that failed before it reached one, or a test that
    /// didn't compile with the old code, shows none, and then an issue that was there before counts too: a look
    /// that wasn't needed costs less than a bug that nobody sees.
    var hasNewKnownIssue: Bool {
        guard outcome(.r11) == .xfail, let old = outcome(.r01),
              old == .xfail || old.group == .red || old == .dncUnit else {
            return false
        }
        let before = knownIssueRecord(.r01)
        let after = Set(knownIssueRecord(.r11)?.happened ?? [])
        return before?.notRecorded == true || !after.isSubset(of: before?.happened ?? [])
    }

    private func knownIssueRecord(_ arm: Arm) -> KnownIssueRecord? {
        cells.first { $0.arm == arm }?.cell.knownIssues
    }
}
