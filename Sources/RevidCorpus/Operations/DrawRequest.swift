/// `corpus draw`'s arguments.
public struct DrawRequest: Hashable, Sendable {
    /// The draw's name.
    public var name: String
    /// The split it draws from.
    public var split: CorpusSplit
    /// Repositories to draw (m).
    public var repos: Int
    /// Pull requests per repository (k).
    public var perRepo: Int
    /// The draw seed; nil means `<frame seed>|<name>`.
    public var seed: String?
    /// The current UTC day, read once at the command boundary when the draw may fetch: a pull-request
    /// file is fetched only once the frame's window has closed (its end before this day). Nil skips the
    /// check (the logic itself never reads the clock, NFR-1).
    public var today: CorpusDay?

    /// A request of the given values.
    public init(
        name: String, split: CorpusSplit, repos: Int, perRepo: Int, seed: String? = nil, today: CorpusDay? = nil
    ) {
        self.name = name
        self.split = split
        self.repos = repos
        self.perRepo = perRepo
        self.seed = seed
        self.today = today
    }
}
