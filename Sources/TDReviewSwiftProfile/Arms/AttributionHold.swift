/// E101: tests that already ran alone and were running again when a together run crashed beside
/// fresh suspects. They wait until those suspects have run alone: when one of them crashes alone the
/// crash is explained and the held tests return to the pool; otherwise they are set aside.
struct AttributionHold {
    /// The held tests, sorted (``PendingTest/precedes(_:_:)``).
    var tests: [PendingTest]
    /// The ``PendingTest/id``s of the run's fresh suspects, for membership only.
    var suspects: Set<String>
}
