import Foundation
@testable import TDReviewCorpus
import Testing

@Suite("§13.3: ordinary merged pull requests, read page by page")
struct PullRequestEnumeratorTests {
    private let repo = CorpusFixtures.repo(17)

    private func fetch(_ pages: [Data]) throws -> (PullRequestFile, FakeCorpusHost) {
        var remaining = pages
        let host = FakeCorpusHost { _ in
            guard !remaining.isEmpty else {
                throw CorpusError.host("no page left")
            }
            return remaining.removeFirst()
        }
        let file = try PullRequestEnumerator.fetch(
            repository: repo, window: CorpusFixtures.window, asOf: CorpusFixtures.asOf, host: host
        )
        return (file, host)
    }

    @Test("Bots, reverts, other base branches and missing merge commits are excluded, with their reason")
    func exclusions() throws {
        let nodes = [
            CorpusFixtures.pullRequestNode(1),
            CorpusFixtures.pullRequestNode(2, author: ["__typename": "Bot", "login": "dependabot"]),
            CorpusFixtures.pullRequestNode(3, author: ["__typename": "User", "login": "renovate[bot]"]),
            CorpusFixtures.pullRequestNode(4, title: "Revert \"Change something\""),
            CorpusFixtures.pullRequestNode(5, base: "release/1.0"),
            CorpusFixtures.pullRequestNode(6, merge: false),
            CorpusFixtures.pullRequestNode(7, author: nil),
            CorpusFixtures.pullRequestNode(8, title: "Reverting the cache is not a revert"),
        ]
        let (file, _) = try fetch([try CorpusFixtures.page(databaseId: 17, nodes: nodes)])
        let byNumber = Dictionary(uniqueKeysWithValues: file.prs.map { ($0.number, $0) })
        #expect(byNumber[1]?.ordinary == true)
        #expect(byNumber[2]?.exclusion == .bot)
        #expect(byNumber[3]?.exclusion == .bot)
        #expect(byNumber[4]?.exclusion == .revert)
        #expect(byNumber[5]?.exclusion == .notDefaultBranch)
        #expect(byNumber[6]?.exclusion == .noMergeCommit)
        #expect(byNumber[7]?.authorKind == .ghost)
        #expect(byNumber[7]?.ordinary == true)
        #expect(byNumber[8]?.ordinary == true)
        #expect(file.prs.allSatisfy { $0.ordinary == ($0.exclusion == nil) })
    }

    @Test("Pull requests merged outside the window are only counted")
    func window() throws {
        let nodes = [
            CorpusFixtures.pullRequestNode(1, mergedAt: "2024-12-01T00:00:00Z"),
            CorpusFixtures.pullRequestNode(2, mergedAt: "2024-11-30T23:59:59Z"),
            CorpusFixtures.pullRequestNode(3, mergedAt: "2026-12-01T23:59:59Z"),
            CorpusFixtures.pullRequestNode(4, mergedAt: "2026-12-02T00:00:00Z"),
        ]
        let (file, _) = try fetch([try CorpusFixtures.page(databaseId: 17, nodes: nodes)])
        #expect(file.prs.map(\.number) == [1, 3])
        #expect(file.outsideWindowCount == 2)
        #expect(file.fetchedMergedTotal == 4)
        #expect(file.windowStart.description == "2024-12-01")
        #expect(file.prs.first?.mergedDay.description == "2024-12-01")
    }

    @Test("Pages are followed by cursor and the records sorted by number")
    func pagination() throws {
        let first = try CorpusFixtures.page(
            databaseId: 17,
            nodes: [CorpusFixtures.pullRequestNode(9), CorpusFixtures.pullRequestNode(3)],
            cursor: "Y3Vyc29y"
        )
        let second = try CorpusFixtures.page(databaseId: 17, nodes: [CorpusFixtures.pullRequestNode(5)])
        let (file, host) = try fetch([first, second])
        #expect(file.prs.map(\.number) == [3, 5, 9])
        #expect(host.queries.count == 2)
        #expect(host.queries[1].contains("after: \"Y3Vyc29y\""))
        #expect(!host.queries[0].contains("after:"))
        #expect(host.queries[0].contains("owner: \"owner17\", name: \"repo17\""))
        #expect(host.queries[0].contains("states: MERGED, first: 100"))
    }

    @Test("Titles are never stored, only the exclusion derived from them")
    func noTitles() throws {
        let nodes = [CorpusFixtures.pullRequestNode(1, title: "Secret plan")]
        let (file, _) = try fetch([try CorpusFixtures.page(databaseId: 17, nodes: nodes)])
        let text = String(bytes: try CorpusCoding.json(file), encoding: .utf8) ?? ""
        #expect(!text.contains("Secret plan"))
        #expect(!text.contains("title"))
        #expect(!text.contains("someone"))
    }

    @Test("A repository that now resolves to another databaseId is unreachable: identity-changed")
    func identityChange() throws {
        let page = try CorpusFixtures.page(databaseId: 99, nodes: [CorpusFixtures.pullRequestNode(1)])
        #expect { try fetch([page]) } throws: { error in
            (error as? RepositoryUnreachable)?.reason == .identityChanged
        }
    }

    @Test("A null repository with a NOT_FOUND error is unreachable: not-found")
    func notFound() throws {
        #expect { try fetch([try CorpusFixtures.notFoundPage()]) } throws: { error in
            (error as? RepositoryUnreachable)?.reason == .notFound
        }
    }

    @Test("A null repository with a FORBIDDEN error (or FORBIDDEN and NOT_FOUND) is unreachable: inaccessible")
    func forbidden() throws {
        #expect { try fetch([try CorpusFixtures.forbiddenPage()]) } throws: { error in
            (error as? RepositoryUnreachable)?.reason == .inaccessible
        }
        let mixed = try CorpusFixtures.json([
            "data": ["repository": NSNull()],
            "errors": [["message": "gone", "type": "NOT_FOUND"], ["message": "blocked", "type": "FORBIDDEN"]],
        ])
        #expect { try fetch([mixed]) } throws: { error in
            (error as? RepositoryUnreachable)?.reason == .inaccessible
        }
    }

    @Test("Any other GraphQL error on a page stops the fetch as a host error, never as unreachable")
    func pageError() throws {
        let body = try CorpusFixtures.json(["errors": [["message": "boom", "type": "INTERNAL"]]])
        #expect(throws: CorpusError.self) { try fetch([body]) }
        let mixed = try CorpusFixtures.json([
            "data": ["repository": NSNull()],
            "errors": [["message": "gone", "type": "NOT_FOUND"], ["message": "slow", "type": "TIMEOUT"]],
        ])
        #expect(throws: CorpusError.self) { try fetch([mixed]) }
    }

    @Test("An unavailable file keeps the frame's identity and window, with no pull requests and zero counts")
    func unavailableFile() throws {
        let file = try PullRequestEnumerator.unavailableFile(
            repository: repo, window: CorpusFixtures.window, asOf: CorpusFixtures.asOf, reason: .notFound
        )
        #expect(file.unavailable == .notFound)
        #expect(file.prs.isEmpty && file.fetchedMergedTotal == 0 && file.outsideWindowCount == 0)
        #expect(file.nameWithOwner == "owner17/repo17")
        let text = String(bytes: try CorpusCoding.json(file), encoding: .utf8) ?? ""
        #expect(text.contains("\"unavailable\" : \"not-found\""))
        let fetched = try fetch([try CorpusFixtures.page(databaseId: 17, nodes: [])]).0
        let plain = String(bytes: try CorpusCoding.json(fetched), encoding: .utf8) ?? ""
        #expect(!plain.contains("unavailable"))
    }

    @Test("A base branch that no longer exists is retired-base-branch; one that exists is not-default-branch")
    func retiredBaseBranch() throws {
        let nodes = [
            CorpusFixtures.pullRequestNode(1, base: "master", baseExists: false),
            CorpusFixtures.pullRequestNode(2, base: "release/1.0"),
            CorpusFixtures.pullRequestNode(3, base: "main", baseExists: false),
        ]
        let (file, host) = try fetch([try CorpusFixtures.page(databaseId: 17, nodes: nodes)])
        let byNumber = Dictionary(uniqueKeysWithValues: file.prs.map { ($0.number, $0) })
        #expect(byNumber[1]?.exclusion == .retiredBaseBranch)
        #expect(byNumber[2]?.exclusion == .notDefaultBranch)
        #expect(byNumber[3]?.ordinary == true)
        #expect(host.queries[0].contains("baseRef { name }"))
    }
}
