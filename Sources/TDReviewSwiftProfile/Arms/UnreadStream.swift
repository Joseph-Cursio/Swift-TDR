import TDReviewCore

/// E124: why a Swift Testing run, first or rerun, has tests whose results TD-Review cannot read: a test target is built
/// with another swift-testing than the toolchain's. Running them again would write the same, so that settles them.
struct UnreadStream: Hashable, Sendable {
    enum Cause: Hashable, Sendable {
        /// The library wrote other versions than the one asked for (SW-2).
        case otherVersions(UnreadRecords)
        /// The library refused the version asked for and ran no test.
        case refused
        /// The run succeeded and wrote no channel file.
        case missing
    }

    private static let library = "a test target is built with another swift-testing than the toolchain's, which "
    private static let nothingWritten = "the test run succeeded and wrote no event stream, as a swift-testing too old "
        + "to write one does"

    var cause: Cause
    /// The version asked for.
    var requested: String
    /// The watchdog stopped the run.
    var stopped: Bool
    /// The run ended by itself and with success.
    var succeeded: Bool

    /// `found` are the versions the channel file held beside `requested`, or instead of it. `nil` when nothing shows
    /// another library: every record was read, or the run may have crashed (E101).
    init?(run: ProcessOutcome?, wroteStream: Bool, found: UnreadRecords?, console: String, requested: String) {
        if let found {
            cause = .otherVersions(found)
        } else if let run, !run.termination.succeeded, Self.refuses(console, requested) {
            cause = .refused
        } else if let run, run.termination.succeeded, !run.timedOut, !wroteStream {
            cause = .missing
        } else {
            return nil
        }
        self.requested = requested
        stopped = run?.timedOut == true
        succeeded = run.map { $0.termination.succeeded && !$0.timedOut } ?? false
    }

    /// What was written in other versions; `nil` when nothing was.
    var records: UnreadRecords? {
        if case .otherVersions(let records) = cause { records } else { nil }
    }

    /// The raw outcome of an INFRA cell (NO-1).
    var reason: String {
        switch cause {
        case .otherVersions(let found):
            Self.library + "wrote event stream version \(found.versions.joined(separator: ", ")) (TD-Review asked for "
                + "\(requested))" + (found.endedEarly ? earlyEnd : "")

        case .refused:
            Self.library + "does not write event stream version \(requested)"

        case .missing:
            Self.nothingWritten
        }
    }

    private var earlyEnd: String {
        stopped
            ? "; the watchdog stopped the run before such a target's tests had ended"
            : "; a process of such a target died before its tests had ended"
    }

    /// swift-testing 6.3 stops at a later version than its own with a line of its own on the console.
    private static func refuses(_ console: String, _ requested: String) -> Bool {
        console.split(whereSeparator: \.isNewline)
            .contains { $0.hasPrefix("Event stream version \(requested) is experimental.") }
    }

    /// Whether this is why a test of `target` has no result. Records of another version name their targets. Without a
    /// name it may be any target no readable process listed, but after a stop such a target may not have started.
    func covers(_ target: String) -> Bool {
        records?.modules?.contains(target) ?? !stopped
    }

    /// Whether records of another version name `target`, which settles it whatever an earlier run seemed to show.
    func names(_ target: String) -> Bool {
        records?.modules?.contains(target) == true
    }

    /// Whether the run shows that the binary holds no selected test of `target`: every process ended well, and none
    /// listed one in any version.
    func holdsNone(of target: String) -> Bool {
        succeeded && records?.modules?.contains(target) == false
    }

    /// The warnings for the INFRA cells of `tests` with such a reason, one per reason, sorted.
    static func warnings(for tests: [TestRunResult]) -> [String] {
        let reasons = tests.compactMap { test -> String? in
            guard case .infra(let raw?) = test.cell?.outcome else {
                return nil
            }
            return raw.hasPrefix(library) || raw == nothingWritten ? raw : nil
        }
        return Dictionary(grouping: reasons) { $0 }.map { warning($1.count, reason: $0) }.sorted()
    }

    static func warning(_ count: Int, reason: String) -> String {
        "\(count) Swift Testing \(count == 1 ? "test has" : "tests have") no result TD-Review can read, so "
            + "\(count == 1 ? "it reads" : "they read") INFRA: \(reason)"
    }
}
