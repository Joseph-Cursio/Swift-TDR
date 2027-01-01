/// One drawn pull request's line in `build.json`: the landed pair TD-Review ran on, its buildability
/// status, TD-Review's exit code, and per side the cause, the one deciding line (absolute paths scrubbed,
/// NFR-1) and the files compile repair excluded. Timing stays in `build-timing.json` (NFR-1).
public struct BuildEntry: Codable, Hashable, Sendable {
    /// `owner/name#N`.
    public var id: String
    /// The outcome.
    public var status: BuildStatus
    /// Why a `not-run` entry was not built.
    public var detail: String?
    /// The landed pair's base TD-Review ran on (the screen's at build time); nil when TD-Review did not run.
    public var landedBase: String?
    /// The landed pair's head TD-Review ran on; nil when TD-Review did not run.
    public var landedHead: String?
    /// TD-Review's exit code; nil when TD-Review did not run.
    public var exitCode: Int?
    /// The base side's cause.
    public var causeBase: BuildCause?
    /// The head side's cause.
    public var causeHead: BuildCause?
    /// The line that decided the base side's cause or status.
    public var evidenceBase: String?
    /// The line that decided the head side's cause or status.
    public var evidenceHead: String?
    /// EX-10's resolution cutoff passed to TD-Review: the pull request's UTC merge day.
    public var cutoff: String?
    /// TD-Review's header lines about the cutoff and a missing `Package.resolved`, verbatim, in its order.
    public var resolutionDisclosures: [String]
    /// The distinct files EX-4's compile repair excluded at the base: absent when TD-Review reported no
    /// repair for the side, 0 when repair ran but excluded no file (it only gave up a target).
    public var repairedFilesBase: Int?
    /// The same at the head.
    public var repairedFilesHead: Int?

    /// An entry of the given values.
    public init(
        id: String,
        status: BuildStatus,
        detail: String? = nil,
        exitCode: Int? = nil,
        causeBase: BuildCause? = nil,
        causeHead: BuildCause? = nil,
        evidenceBase: String? = nil,
        evidenceHead: String? = nil,
        cutoff: String? = nil,
        resolutionDisclosures: [String] = [],
        repairedFilesBase: Int? = nil,
        repairedFilesHead: Int? = nil
    ) {
        self.id = id
        self.status = status
        self.detail = detail
        self.exitCode = exitCode
        self.causeBase = causeBase
        self.causeHead = causeHead
        self.evidenceBase = evidenceBase
        self.evidenceHead = evidenceHead
        self.cutoff = cutoff
        self.resolutionDisclosures = resolutionDisclosures
        self.repairedFilesBase = repairedFilesBase
        self.repairedFilesHead = repairedFilesHead
    }

    /// Whether this entry holds a result for another landed pair than `screen`'s: TD-Review ran on a
    /// recorded pair (the entry is not `not-run`) and the screen now names another (or none), as after a
    /// re-screen that found the pull ref. An entry with no recorded pair is never stale, and a `not-fetched`
    /// screen read no pair, so it makes no entry stale: a failed connection does not undo a result.
    public func builtPairDiffers(from screen: ScreenEntry?) -> Bool {
        guard status != .notRun, screen?.status != .notFetched, let landedBase, let landedHead else {
            return false
        }
        return screen?.landedBase != landedBase || screen?.landedHead != landedHead
    }
}
