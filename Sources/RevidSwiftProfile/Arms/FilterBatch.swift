import RevidCore

/// EX-2, E104: one `--filter` of a selection and the tests its patterns were built for. A batch that
/// writes no readable results leaves only these tests pending.
struct FilterBatch: Hashable, Sendable {
    /// The batch's patterns joined with `|`.
    var filter: String
    /// Its tests as ``TestSelection/Pattern/member`` spells them: a bare key stands for every test with
    /// that module, suite path and name (a prefix pattern); one with a tie-breaker file only for the test
    /// declared in that file (a whole runner ID).
    var keys: Set<TestKey>

    /// Whether the test with `key` declared in `file` is one of the batch's tests.
    func contains(_ key: TestKey, file: String) -> Bool {
        var member = TestSelection.bare(key)
        if keys.contains(member) {
            return true
        }
        member.tieBreakerFile = file
        return keys.contains(member)
    }
}
