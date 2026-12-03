/// What a frame is built with: its source snapshot, window, seed and split parameters.
public struct FrameSettings: Hashable, Sendable {
    /// The package list's commit.
    public var packagelistCommit: String
    /// SHA-256 of the package list's bytes.
    public var packagesSha256: String
    /// The frame's day.
    public var asOf: CorpusDay
    /// The window's length in days.
    public var windowDays: Int
    /// The frame seed.
    public var seed: String
    /// The tuning share, in thousandths.
    public var tuningPermille: Int
    /// The contamination list's `owner/name` entries.
    public var contamination: [String]

    /// Settings of the given values.
    public init(
        packagelistCommit: String,
        packagesSha256: String,
        asOf: CorpusDay,
        windowDays: Int,
        seed: String,
        tuningPermille: Int,
        contamination: [String]
    ) {
        self.packagelistCommit = packagelistCommit
        self.packagesSha256 = packagesSha256
        self.asOf = asOf
        self.windowDays = windowDays
        self.seed = seed
        self.tuningPermille = tuningPermille
        self.contamination = contamination
    }
}
