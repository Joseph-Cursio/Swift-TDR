/// E101: suspects waiting to be narrowed: halved when ``halvable``, else run alone.
struct AttributionGroup {
    /// Fresh suspects, sorted (``PendingTest/precedes(_:_:)``).
    var tests: [PendingTest]
    /// They were running when a process crashed; a stopped or blind run's suspects are never halved.
    var halvable: Bool
}
