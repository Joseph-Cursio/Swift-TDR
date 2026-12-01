/// SW-11: what a failed build's log says: located errors, link errors, and errors with no
/// location once job and summary lines are set aside.
struct BuildLogReading: Hashable, Sendable {
    /// Distinct, in log order.
    var errors: [BuildError] = []
    /// The log has a linker failure.
    var hasLinkError = false
    /// Error messages with no location (and a macro error whose origin note is missing).
    var unlocated: [String] = []
}
