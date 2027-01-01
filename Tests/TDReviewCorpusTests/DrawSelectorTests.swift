@testable import TDReviewCorpus
import Testing

@Suite("§13.3: two-stage draws are pure, stable and disjoint")
struct DrawSelectorTests {
    private let repos = (1...8).map { CorpusFixtures.repo($0) }
        + (9...10).map { CorpusFixtures.repo($0, split: .tuning) }

    private var files: [Int: PullRequestFile] {
        Dictionary(uniqueKeysWithValues: repos.map { repo in
            let file = CorpusFixtures.pullRequestFile(
                repo, ordinary: (repo.databaseId ?? 0) % 5, excluded: [.bot, .revert]
            )
            return (repo.databaseId ?? 0, file)
        })
    }

    private func parameters(
        _ name: String,
        split: CorpusSplit = .evaluation,
        repos: Int = 5,
        perRepo: Int = 2
    ) -> DrawParameters {
        DrawParameters(name: name, split: split, repos: repos, perRepo: perRepo, seed: "PackageList@test|\(name)")
    }

    private func draw(
        _ name: String,
        frameRepos: [FrameRepo]? = nil,
        earlier: [DrawDocument] = []
    ) throws -> DrawDocument {
        try DrawSelector.draw(
            frame: CorpusFixtures.frame(frameRepos ?? repos),
            pullRequestFiles: files,
            earlierDraws: earlier,
            parameters: parameters(name),
            identity: CorpusFixtures.identity
        )
    }

    @Test("The same inputs give byte-identical draw.json, whatever the input order")
    func pure() throws {
        let first = try CorpusCoding.json(try draw("m1"))
        let second = try CorpusCoding.json(try draw("m1"))
        let reordered = try CorpusCoding.json(try draw("m1", frameRepos: repos.reversed()))
        #expect(first == second)
        #expect(first == reordered)
    }

    @Test("Adding unrelated candidates does not reorder the existing ranking")
    func stableRanking() {
        let before = DrawSelector.rankedRepositories(repos, split: .evaluation, seed: "seed").map(\.databaseId)
        let extra = (100...140).map { CorpusFixtures.repo($0) }
        let after = DrawSelector.rankedRepositories(repos + extra, split: .evaluation, seed: "seed")
            .map(\.databaseId)
            .filter { before.contains($0) }
        #expect(before == after)
        #expect(before.count == 8)
    }

    @Test("A draw takes only repositories of its split, ranked by hash")
    func splitOnly() throws {
        let document = try draw("m1")
        let ranked = DrawSelector.rankedRepositories(repos, split: .evaluation, seed: "PackageList@test|m1")
        #expect(document.repos.map(\.databaseId) == Array(ranked.prefix(5)).map(\.databaseId))
        #expect(document.repos.allSatisfy { $0.databaseId <= 8 })
        #expect(document.reposInSplit == 8)
        #expect(document.repos.map(\.rankHash) == document.repos.map(\.rankHash).sorted())
    }

    @Test("Drawn pull requests are ordinary and sorted by repository then number")
    func ordinaryOnly() throws {
        let document = try draw("m1")
        #expect(document.prs.allSatisfy { $0.number < 1_000 })
        let keys = document.prs.map { ($0.id.split(separator: "#").first.map(String.init) ?? "", $0.number) }
        #expect(keys.map(\.0) == keys.map(\.0).sorted())
        #expect(document.prs.allSatisfy { $0.mergeCommit == "merge\($0.number)" })
    }

    @Test("Inclusion integers: repos drawn, repos in split, PRs drawn and available in the repo")
    func inclusion() throws {
        let document = try draw("m1")
        for repo in document.repos {
            let available = repo.databaseId % 5
            #expect(repo.prsAvailable == available)
            #expect(repo.prsDrawn == min(2, available))
            for drawn in document.prs where drawn.databaseId == repo.databaseId {
                #expect(drawn.inclusion == InclusionIntegers(
                    reposDrawn: 5, reposInSplit: 8, prsDrawnInRepo: min(2, available), prsAvailableInRepo: available
                ))
            }
        }
        #expect(document.prs.count == document.repos.map(\.prsDrawn).reduce(0, +))
    }

    @Test("A later draw excludes the earlier draws' pull requests")
    func disjointByPullRequest() throws {
        let first = try draw("m1")
        let second = try DrawSelector.draw(
            frame: CorpusFixtures.frame(repos),
            pullRequestFiles: files,
            earlierDraws: [first],
            parameters: DrawParameters(
                name: "m2", split: .evaluation, repos: 8, perRepo: 5, seed: "PackageList@test|m1"
            ),
            identity: CorpusFixtures.identity
        )
        #expect(Set(first.prs.map(\.id)).isDisjoint(with: second.prs.map(\.id)))
        for repo in second.repos {
            let taken = first.prs.count { $0.databaseId == repo.databaseId }
            #expect(repo.prsAvailable == repo.databaseId % 5 - taken)
        }
    }

    @Test("Tuning and evaluation draws never share a repository")
    func disjointByRepository() throws {
        let evaluation = try draw("m1")
        let tuning = try DrawSelector.draw(
            frame: CorpusFixtures.frame(repos),
            pullRequestFiles: files,
            earlierDraws: [evaluation],
            parameters: parameters("t1", split: .tuning, repos: 10),
            identity: CorpusFixtures.identity
        )
        #expect(Set(evaluation.repos.map(\.databaseId)).isDisjoint(with: tuning.repos.map(\.databaseId)))
        #expect(tuning.reposInSplit == 2)
    }

    @Test("A selected repository without its pull-request file is a missing input")
    func missingFile() {
        #expect(throws: CorpusError.self) {
            try DrawSelector.draw(
                frame: CorpusFixtures.frame(repos),
                pullRequestFiles: [:],
                earlierDraws: [],
                parameters: parameters("m1"),
                identity: CorpusFixtures.identity
            )
        }
    }

    @Test("Draw names must be plain directory names, and m and k positive")
    func validation() {
        #expect(throws: CorpusError.self) { try parameters("../escape").validate() }
        #expect(throws: CorpusError.self) { try parameters(".hidden").validate() }
        #expect(throws: CorpusError.self) { try parameters("m1", repos: 0).validate() }
        #expect(throws: Never.self) { try parameters("m1-eval_2.a").validate() }
    }
}
