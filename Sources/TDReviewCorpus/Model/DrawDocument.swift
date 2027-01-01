/// `draws/<name>/draw.json`: a draw's header, its repositories in rank order and its pull requests
/// sorted by repository and number. A pure function of the frame, the pull-request files, the
/// earlier draws and the parameters (NFR-1).
public struct DrawDocument: Codable, Hashable, Sendable {
    /// The draw's name.
    public var name: String
    /// The split it draws from.
    public var split: CorpusSplit
    /// The draw seed.
    public var seed: String
    /// Repositories requested (m).
    public var repoCount: Int
    /// Pull requests requested per repository (k).
    public var perRepo: Int
    /// Eligible repositories in the split (M).
    public var reposInSplit: Int
    /// The frame's package-list commit.
    public var packagelistCommit: String
    /// The digest of the frame it was drawn from (``CorpusFrame/digest()``).
    public var frameSha256: String
    /// The TD-Review commit that drew it.
    public var revidCommit: String
    /// The rule table's fingerprint at draw time.
    public var ruleTable: String
    /// The selected repositories, in rank order.
    public var repos: [DrawRepo]
    /// The drawn pull requests, sorted by `owner/name` then number.
    public var prs: [DrawnPullRequest]

    private enum CodingKeys: String, CodingKey {
        case name, split, seed
        case repoCount = "m"
        case perRepo = "k"
        case reposInSplit, packagelistCommit, frameSha256, revidCommit, ruleTable, repos, prs
    }
}
