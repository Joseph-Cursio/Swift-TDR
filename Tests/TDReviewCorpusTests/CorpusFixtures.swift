import Foundation
@testable import TDReviewCorpus

/// Hand-built frame, pull-request and GraphQL data for the corpus tests.
enum CorpusFixtures {
    static let identity = ToolIdentity(
        revidCommit: String(repeating: "a", count: 40), revidDirty: false, ruleTable: "0123456789ab"
    )
    static let asOf = CorpusDay("2026-12-01") ?? CorpusDay(daysSinceEpoch: 0)
    static let window = CorpusWindow(asOf: asOf, days: 730)

    static func header(seed: String = "PackageList@test", repos: [FrameRepo] = []) -> FrameHeader {
        FrameHeader(
            format: 1,
            source: "SwiftPackageIndex/PackageList",
            packagelistCommit: String(repeating: "b", count: 40),
            packagesSha256: String(repeating: "c", count: 64),
            urlCount: repos.count,
            asOf: asOf,
            windowStart: window.start,
            windowEnd: window.end,
            windowDays: 730,
            seed: seed,
            tuningPermille: 300,
            revidCommit: identity.revidCommit,
            revidDirty: false,
            counts: FrameCounts(repos: repos)
        )
    }

    static func repo(_ databaseId: Int, split: CorpusSplit = .evaluation) -> FrameRepo {
        FrameRepo(
            url: "https://github.com/owner\(databaseId)/repo\(databaseId).git",
            databaseId: databaseId,
            nameWithOwner: "owner\(databaseId)/repo\(databaseId)",
            defaultBranch: "main",
            defaultBranchOid: String(repeating: "d", count: 40),
            status: .eligible,
            mergedPrTotal: 10,
            split: split,
            splitReason: .hash
        )
    }

    static func frame(_ repos: [FrameRepo], seed: String = "PackageList@test") -> CorpusFrame {
        CorpusFrame(header: header(seed: seed, repos: repos), repos: repos)
    }

    static func record(_ number: Int, exclusion: PullRequestExclusion? = nil) -> PullRequestRecord {
        PullRequestRecord(
            number: number,
            mergedAt: "2026-06-01T12:00:00Z",
            mergedDay: CorpusDay("2026-06-01") ?? asOf,
            baseRef: exclusion == .notDefaultBranch ? "release" : "main",
            baseRefOid: "base\(number)",
            headRefOid: "head\(number)",
            mergeCommit: exclusion == .noMergeCommit ? nil : "merge\(number)",
            mergeParents: ["parent\(number)"],
            commitCount: 1,
            authorKind: exclusion == .bot ? .bot : .user,
            ordinary: exclusion == nil,
            exclusion: exclusion
        )
    }

    static func pullRequestFile(
        _ repo: FrameRepo,
        ordinary: Int,
        excluded: [PullRequestExclusion] = []
    ) -> PullRequestFile {
        let records = (0..<ordinary).map { record($0 + 1) }
            + excluded.enumerated().map { record(1_000 + $0.offset, exclusion: $0.element) }
        return PullRequestFile(
            databaseId: repo.databaseId ?? 0,
            nameWithOwner: repo.nameWithOwner ?? "",
            defaultBranch: "main",
            asOf: asOf,
            windowStart: window.start,
            windowEnd: window.end,
            fetchedMergedTotal: records.count,
            outsideWindowCount: 0,
            prs: records
        )
    }

    /// GraphQL JSON for one repository alias.
    static func repositoryNode(
        _ databaseId: Int,
        _ nameWithOwner: String,
        archived: Bool = false,
        fork: Bool = false,
        mirror: Bool = false,
        defaultBranch: String? = "main"
    ) -> [String: Any] {
        [
            "databaseId": databaseId,
            "nameWithOwner": nameWithOwner,
            "isArchived": archived,
            "isFork": fork,
            "isMirror": mirror,
            "defaultBranchRef": defaultBranch.map { ["name": $0, "target": ["oid": "oid\(databaseId)"]] as Any }
                ?? NSNull(),
            "pullRequests": ["totalCount": databaseId % 7],
        ]
    }

    /// GraphQL JSON for one pull request.
    static func pullRequestNode(
        _ number: Int,
        mergedAt: String = "2026-06-01T12:00:00Z",
        base: String = "main",
        baseExists: Bool = true,
        merge: Bool = true,
        author: [String: String]? = ["__typename": "User", "login": "someone"],
        title: String = "Change something"
    ) -> [String: Any] {
        [
            "number": number,
            "mergedAt": mergedAt,
            "baseRefName": base,
            "baseRef": baseExists ? ["name": base] as Any : NSNull(),
            "baseRefOid": "base\(number)",
            "headRefOid": "head\(number)",
            "mergeCommit": merge
                ? ["oid": "merge\(number)", "parents": ["nodes": [["oid": "parent\(number)"]]]] as Any
                : NSNull(),
            "commits": ["totalCount": 1],
            "author": author.map { $0 as Any } ?? NSNull(),
            "title": title,
        ]
    }

    /// A null repository with a `NOT_FOUND` error, as GitHub answers for a deleted or private one.
    static func notFoundPage() throws -> Data {
        try json([
            "data": ["repository": NSNull()],
            "errors": [
                [
                    "type": "NOT_FOUND", "path": ["repository"],
                    "message": "Could not resolve to a Repository with the name 'x/y'.",
                ],
            ],
        ])
    }

    /// A null repository with a `FORBIDDEN` error: GitHub resolves the name but blocks access.
    static func forbiddenPage() throws -> Data {
        try json([
            "data": ["repository": NSNull()],
            "errors": [["type": "FORBIDDEN", "path": ["repository"], "message": "Repository access blocked"]],
        ])
    }

    /// A pull-request page response.
    static func page(databaseId: Int, nodes: [[String: Any]], cursor: String? = nil) throws -> Data {
        let connection: [String: Any] = [
            "totalCount": nodes.count,
            "pageInfo": ["hasNextPage": cursor != nil, "endCursor": cursor.map { $0 as Any } ?? NSNull()],
            "nodes": nodes,
        ]
        let body: [String: Any] = ["data": ["repository": ["databaseId": databaseId, "pullRequests": connection]]]
        return try JSONSerialization.data(withJSONObject: body, options: [.sortedKeys])
    }

    static func json(_ object: Any) throws -> Data {
        try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])
    }
}
