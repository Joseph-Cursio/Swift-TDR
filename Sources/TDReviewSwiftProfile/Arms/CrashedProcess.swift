/// E101: one crashed process of an attribution, for CR1: the tests running in it, and the tests it
/// left without an outcome that were not running.
struct CrashedProcess {
    /// Its running tests, sorted (``PendingTest/precedes(_:_:)``).
    var running: [PendingTest]
    /// Its tests that had not started or had no cell, sorted; they decide whether a process with no
    /// running test was examined.
    var waiting: [PendingTest]
}
