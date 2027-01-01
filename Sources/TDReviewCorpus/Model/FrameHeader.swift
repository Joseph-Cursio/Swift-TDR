/// `frame.json`: where the frame came from, its window, seed and split parameters, the tool that
/// built it and its counts (§13.3: a frame frozen before the first draw).
public struct FrameHeader: Codable, Hashable, Sendable {
    /// The file format.
    public var format: Int
    /// The frame's source list.
    public var source: String
    /// The package list's commit.
    public var packagelistCommit: String
    /// SHA-256 of the package list's bytes.
    public var packagesSha256: String
    /// The URLs in the package list.
    public var urlCount: Int
    /// The day the frame describes.
    public var asOf: CorpusDay
    /// The merge window's first day.
    public var windowStart: CorpusDay
    /// The merge window's last day (`as_of`).
    public var windowEnd: CorpusDay
    /// The window's length in days.
    public var windowDays: Int
    /// The frame seed: the split hash's seed and the default draw seeds' prefix.
    public var seed: String
    /// The tuning share, in thousandths.
    public var tuningPermille: Int
    /// The TD-Review commit that built the frame.
    public var revidCommit: String
    /// Whether that commit's tracked tree was dirty.
    public var revidDirty: Bool
    /// The frame's counts.
    public var counts: FrameCounts

    /// The merge window.
    public var window: CorpusWindow {
        CorpusWindow(start: windowStart, end: windowEnd)
    }
}
