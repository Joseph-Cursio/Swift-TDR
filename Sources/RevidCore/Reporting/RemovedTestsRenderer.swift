/// E129: the headline's line on the tests that the pull request deletes or silences. "guarantees removed" only counts
/// them, and at the lower levels their names are in a folded part of the comment.
enum RemovedTestsRenderer {
    /// At most this many tests are named; `--all` and the JSON have every one.
    static let cap = 3

    /// `2 tests deleted or silenced: LedgerTests/a() (deleted, X1 Deleted (silenced) instead of fixed), LedgerTests/b()
    /// (silenced, X2 Redundant removal)`; `nil` when there is none. `name` spells a test's key, as in
    /// ``HeadFailuresRenderer``.
    static func line(_ tests: [RemovedTest], name: (String) -> String) -> String? {
        guard !tests.isEmpty else {
            return nil
        }
        let named = tests.prefix(cap).map { test in
            "\(name(test.key.description)) (\(test.isDeleted ? "deleted" : "silenced"), \(test.finding))"
        }
        return (tests.count == 1 ? "1 test" : "\(tests.count) tests") + " deleted or silenced: "
            + named.joined(separator: ", ") + (tests.count > cap ? " +\(tests.count - cap) more" : "")
    }
}
