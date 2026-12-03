/// `corpus frame`'s arguments.
public struct FrameRequest: Hashable, Sendable {
    /// The default window, in days.
    public static let defaultWindowDays = 730
    /// The default tuning share, in thousandths.
    public static let defaultTuningPermille = 300

    /// The frame's day (required: the logic never reads the clock, NFR-1).
    public var asOf: CorpusDay
    /// The package list's commit; nil resolves the current `main`.
    public var packagelistCommit: String?
    /// The window's length in days.
    public var windowDays: Int
    /// The tuning share, in thousandths.
    public var tuningPermille: Int
    /// The frame seed; nil means `PackageList@<commit>`.
    public var seed: String?
    /// Whether an existing frame may be replaced (never once a draw exists).
    public var force: Bool
    /// The current UTC day, read once at the command boundary: `asOf` must be before it, so the window
    /// has closed and every pull-request file, fetched whenever a draw first selects its repository,
    /// sees the same population. Nil skips the check (the logic itself never reads the clock, NFR-1).
    public var today: CorpusDay?

    /// A request of the given values.
    public init(
        asOf: CorpusDay,
        packagelistCommit: String? = nil,
        windowDays: Int = Self.defaultWindowDays,
        tuningPermille: Int = Self.defaultTuningPermille,
        seed: String? = nil,
        force: Bool = false,
        today: CorpusDay? = nil
    ) {
        self.asOf = asOf
        self.packagelistCommit = packagelistCommit
        self.windowDays = windowDays
        self.tuningPermille = tuningPermille
        self.seed = seed
        self.force = force
        self.today = today
    }
}
