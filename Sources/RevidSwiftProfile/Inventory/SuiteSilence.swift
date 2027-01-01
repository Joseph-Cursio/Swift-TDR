/// What `@Suite` traits say about whether a type's tests run.
struct SuiteSilence {
    /// SW-15, D4: `.disabled(…)` and `.enabled(if:)`.
    var markers: [SilenceMarker] = []
    /// E141: one of the traits keeps the tests from ever running.
    var isSwitchedOff = false

    mutating func add(_ other: Self) {
        markers += other.markers
        isSwitchedOff = isSwitchedOff || other.isSwitchedOff
    }
}
