/// The merge window `[as_of − window_days, as_of]`, by UTC calendar day, both ends included.
public struct CorpusWindow: Hashable, Sendable {
    /// The first day.
    public var start: CorpusDay
    /// The last day.
    public var end: CorpusDay

    /// The window from `start` to `end`.
    public init(start: CorpusDay, end: CorpusDay) {
        self.start = start
        self.end = end
    }

    /// The window of `days` days before `asOf`, ending on it.
    public init(asOf: CorpusDay, days: Int) {
        self.init(start: asOf.adding(days: -days), end: asOf)
    }

    /// Whether `day` lies inside the window.
    public func contains(_ day: CorpusDay) -> Bool {
        start <= day && day <= end
    }
}
