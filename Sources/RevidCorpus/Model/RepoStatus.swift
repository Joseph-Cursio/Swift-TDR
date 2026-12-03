/// Whether a frame URL is a sampling unit of the frame.
public enum RepoStatus: String, Codable, CaseIterable, Hashable, Sendable {
    /// A frame unit: it may be drawn (it can still contribute zero pull requests).
    case eligible
    /// Excluded, with a recorded ``RepoExclusion``.
    case excluded
}
