/// The frame header's counts: every frame URL is counted once by status and, when excluded, once
/// by reason; eligible repositories once by split.
public struct FrameCounts: Codable, Hashable, Sendable {
    /// URLs per ``RepoStatus`` raw value, zeros included.
    public var byStatus: [String: Int]
    /// Excluded URLs per ``RepoExclusion`` raw value, zeros included.
    public var byExclusion: [String: Int]
    /// Eligible repositories per ``CorpusSplit`` raw value, zeros included.
    public var bySplit: [String: Int]
    /// Eligible repositories forced to tuning by the contamination list.
    public var contamination: Int

    /// The counts of `repos`.
    public init(repos: [FrameRepo]) {
        byStatus = Dictionary(uniqueKeysWithValues: RepoStatus.allCases.map { status in
            (status.rawValue, repos.count { $0.status == status })
        })
        byExclusion = Dictionary(uniqueKeysWithValues: RepoExclusion.allCases.map { reason in
            (reason.rawValue, repos.count { $0.exclusion == reason })
        })
        bySplit = Dictionary(uniqueKeysWithValues: CorpusSplit.allCases.map { split in
            (split.rawValue, repos.count { $0.split == split })
        })
        contamination = repos.count { $0.splitReason == .contamination }
    }
}
