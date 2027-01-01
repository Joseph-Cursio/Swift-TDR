/// `contamination.json`: repositories TD-Review was developed or tuned on. They are forced into the
/// tuning split, so no evaluation draw scores rules on them (§13.3).
public struct ContaminationList: Codable, Hashable, Sendable {
    /// `owner/name` entries, sorted; matched case-insensitively.
    public var repositories: [String]

    /// A list of `repositories`.
    public init(repositories: [String]) {
        self.repositories = repositories
    }
}
