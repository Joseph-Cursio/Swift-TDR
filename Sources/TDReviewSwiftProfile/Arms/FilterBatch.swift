import TDReviewCore

/// EX-2, E104: one `--filter` of a selection and the tests its patterns were built for. A batch that
/// writes no readable results leaves only these tests pending.
struct FilterBatch: Hashable, Sendable {
    /// The batch's patterns joined with `|`.
    var filter: String
    /// Its tests as ``TestSelection/Pattern/member`` spells them: a bare key stands for every test with
    /// that module, suite path and name (a prefix pattern); one with a file only for the test declared
    /// there, at that line when it has one (a whole runner ID).
    var tests: Set<PlacedTest>

    /// Whether the test with `key`, declared in `file` from `line` on, is one of the batch's tests.
    func contains(_ key: TestKey, file: String, line: Int) -> Bool {
        let bare = TestSelection.bare(key)
        return [
            PlacedTest(key: bare), PlacedTest(key: bare, file: file), PlacedTest(key: bare, file: file, line: line),
        ]
        .contains(where: tests.contains)
    }
}
