/// §13.3's draws, two-stage and pure: the same frame, pull-request files, earlier draws and
/// parameters give the same ``DrawDocument`` byte for byte (NFR-1).
///
/// Stage one ranks the split's eligible repositories by ``RankHash/repository(seed:databaseId:)``
/// and takes the first m. Stage two takes, per selected repository, its ordinary pull requests not
/// in any earlier draw, ranks them by ``RankHash/pullRequest(seed:databaseId:number:)`` and takes
/// the first k. Evaluation draws are disjoint from tuning by repository (the split) and from earlier
/// draws by pull request (the earlier draws passed in). Every drawn pull request records the
/// integers of its inclusion probability.
public enum DrawSelector {
    /// The split's eligible repositories, ranked by hash (ties, which SHA-256 makes theoretical, by id).
    public static func rankedRepositories(
        _ frameRepos: [FrameRepo],
        split: CorpusSplit,
        seed: String
    ) -> [RankedRepository] {
        frameRepos.compactMap { repo -> RankedRepository? in
            guard repo.status == .eligible, repo.split == split, let databaseId = repo.databaseId,
                  let nameWithOwner = repo.nameWithOwner else {
                return nil
            }
            let hash = RankHash.repository(seed: seed, databaseId: databaseId)
            return RankedRepository(databaseId: databaseId, nameWithOwner: nameWithOwner, rankHash: hash)
        }
        .sorted { ($0.rankHash, $0.databaseId) < ($1.rankHash, $1.databaseId) }
    }

    /// Stage one: the first m ranked repositories, and M.
    public static func selectRepositories(
        _ frameRepos: [FrameRepo],
        parameters: DrawParameters
    ) -> RepositorySelection {
        let ranked = rankedRepositories(frameRepos, split: parameters.split, seed: parameters.seed)
        return RepositorySelection(reposInSplit: ranked.count, selected: Array(ranked.prefix(parameters.repos)))
    }

    /// The draw. `pullRequestFiles` holds at least the selected repositories' files, by `databaseId`;
    /// a missing one throws ``CorpusError/missingInput(_:)``.
    public static func draw(
        frame: CorpusFrame,
        pullRequestFiles: [Int: PullRequestFile],
        earlierDraws: [DrawDocument],
        parameters: DrawParameters,
        identity: ToolIdentity
    ) throws -> DrawDocument {
        try parameters.validate()
        let selection = selectRepositories(frame.repos, parameters: parameters)
        let taken = Set(earlierDraws.flatMap(\.prs).map { drawn in
            PullRequestKey(databaseId: drawn.databaseId, number: drawn.number)
        })
        var repos: [DrawRepo] = []
        var prs: [(nameWithOwner: String, pr: DrawnPullRequest)] = []
        for repository in selection.selected {
            guard let file = pullRequestFiles[repository.databaseId] else {
                throw CorpusError.missingInput(
                    "prs/\(repository.databaseId).json (\(repository.nameWithOwner)) has not been fetched"
                )
            }
            let available = file.prs.filter { record in
                record.ordinary && record.mergeCommit != nil
                    && !taken.contains(PullRequestKey(databaseId: repository.databaseId, number: record.number))
            }
            let chosen = ranked(available, databaseId: repository.databaseId, seed: parameters.seed)
                .prefix(parameters.perRepo)
            repos.append(DrawRepo(
                databaseId: repository.databaseId,
                nameWithOwner: repository.nameWithOwner,
                rankHash: repository.rankHash,
                prsAvailable: available.count,
                prsDrawn: chosen.count,
                unavailable: file.unavailable
            ))
            let inclusion = InclusionIntegers(
                reposDrawn: selection.selected.count,
                reposInSplit: selection.reposInSplit,
                prsDrawnInRepo: chosen.count,
                prsAvailableInRepo: available.count
            )
            prs += chosen.map { (repository.nameWithOwner, drawn($0, repository: repository, inclusion: inclusion)) }
        }
        return DrawDocument(
            name: parameters.name,
            split: parameters.split,
            seed: parameters.seed,
            repoCount: parameters.repos,
            perRepo: parameters.perRepo,
            reposInSplit: selection.reposInSplit,
            packagelistCommit: frame.header.packagelistCommit,
            frameSha256: try frame.digest(),
            revidCommit: identity.revidCommit,
            ruleTable: identity.ruleTable,
            repos: repos,
            prs: prs.sorted { ($0.nameWithOwner, $0.pr.number) < ($1.nameWithOwner, $1.pr.number) }.map(\.pr)
        )
    }

    /// `records` ranked by their pull-request hash.
    private static func ranked(_ records: [PullRequestRecord], databaseId: Int, seed: String) -> [PullRequestRecord] {
        records
            .map { (RankHash.pullRequest(seed: seed, databaseId: databaseId, number: $0.number), $0) }
            .sorted { ($0.0, $0.1.number) < ($1.0, $1.1.number) }
            .map(\.1)
    }

    private static func drawn(
        _ record: PullRequestRecord,
        repository: RankedRepository,
        inclusion: InclusionIntegers
    ) -> DrawnPullRequest {
        DrawnPullRequest(
            id: "\(repository.nameWithOwner)#\(record.number)",
            databaseId: repository.databaseId,
            number: record.number,
            url: "https://github.com/\(repository.nameWithOwner)/pull/\(record.number)",
            mergedDay: record.mergedDay,
            mergeCommit: record.mergeCommit ?? "",
            mergeParents: record.mergeParents,
            headRefOid: record.headRefOid,
            baseRefOid: record.baseRefOid,
            commitCount: record.commitCount,
            inclusion: inclusion
        )
    }
}
