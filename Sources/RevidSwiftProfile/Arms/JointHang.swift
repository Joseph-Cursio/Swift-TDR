/// E121: the tests of a stopped group that all got an outcome when it was halved: what stopped it may be two or
/// more tests running in one process, of which some may have ended before the stop.
struct JointHang {
    /// Sorted (``PendingTest/precedes(_:_:)``).
    var tests: [PendingTest]
    /// Where the group was halved: neither `tests[..<cut]` nor `tests[cut...]` hung.
    var cut: Int
    /// The stopped run wrote no results, so which of them were running is not known.
    var blind: Bool
    /// Tests that had ended in the stopped process, in the order they are tried (``AttributionGroup/ended``).
    var ended: [PendingTest]

    /// What is rerun and searched. With tests that had ended it begins with them, and nothing is known of its prefixes.
    var candidates: [PendingTest] { ended + tests }
    /// Prefixes of ``candidates`` up to this one did not hang.
    var quiet: Int { ended.isEmpty ? cut : 0 }
}
