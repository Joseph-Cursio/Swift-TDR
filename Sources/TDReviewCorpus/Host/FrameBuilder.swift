import Foundation

/// §13.3's frame: every package-list URL screened on GitHub with aliased GraphQL queries,
/// ``batchSize`` repositories per query, sequentially. Each URL becomes one ``FrameRepo``: eligible
/// (with its split) or excluded with its reason, never dropped.
///
/// Exclusions are decided in this order: `not-found` (the URL does not parse, or the alias came back
/// null with a `NOT_FOUND` error), `inaccessible` (null with a `FORBIDDEN` error), `duplicate` (a later
/// URL, in sorted URL order, resolving to a `databaseId` an earlier URL already has), `archived`, `fork`,
/// `mirror`, `no-default-branch`.
public enum FrameBuilder {
    /// Repositories per GraphQL query: 100 aliases drew HTTP 502s, 25 did not.
    public static let batchSize = 25

    /// The URLs of a `packages.json` (a JSON array of strings), sorted.
    public static func urls(fromPackageList data: Data) throws -> [String] {
        do {
            return try JSONDecoder().decode([String].self, from: data).sorted()
        } catch {
            throw CorpusError.invalidInput("packages.json is not a JSON array of strings: \(error)")
        }
    }

    /// One aliased query, `r0` to `r<n-1>`, for `coordinates`.
    public static func query(for coordinates: [RepositoryCoordinates]) -> String {
        let aliases = coordinates.enumerated().map { index, item in
            "r\(index): repository(owner: \(GraphQLLiteral.string(item.owner)), "
                + "name: \(GraphQLLiteral.string(item.name))) { \(RepositoryNode.selection) }"
        }
        return "query {\n" + aliases.map { "  " + $0 }.joined(separator: "\n") + "\n}"
    }

    /// Screens `urls` on `host` and builds the frame.
    public static func build(
        urls: [String],
        settings: FrameSettings,
        identity: ToolIdentity,
        host: any CorpusHost
    ) throws -> CorpusFrame {
        let assigner = try SplitAssigner(
            seed: settings.seed, tuningPermille: settings.tuningPermille, contamination: settings.contamination
        )
        let sortedURLs = urls.sorted()
        let coordinates = sortedURLs.map(RepositoryCoordinates.init(url:))
        let lookups = try resolve(coordinates, host: host)
        var seen: Set<Int> = []
        let repos = sortedURLs.indices.map { index in
            repo(url: sortedURLs[index], lookup: lookups[index] ?? .notFound, seen: &seen, assigner: assigner)
        }
        let window = CorpusWindow(asOf: settings.asOf, days: settings.windowDays)
        let header = FrameHeader(
            format: 1,
            source: "SwiftPackageIndex/PackageList",
            packagelistCommit: settings.packagelistCommit,
            packagesSha256: settings.packagesSha256,
            urlCount: urls.count,
            asOf: settings.asOf,
            windowStart: window.start,
            windowEnd: window.end,
            windowDays: settings.windowDays,
            seed: settings.seed,
            tuningPermille: settings.tuningPermille,
            revidCommit: identity.revidCommit,
            revidDirty: identity.revidDirty,
            counts: FrameCounts(repos: repos)
        )
        return CorpusFrame(header: header, repos: repos)
    }

    /// The lookup of each queried coordinate (by index); unparsable URLs are never queried.
    static func resolve(
        _ coordinates: [RepositoryCoordinates?],
        host: any CorpusHost
    ) throws -> [Int: RepositoryLookup] {
        let queried = coordinates.indices.filter { coordinates[$0] != nil }
        var nodes: [Int: RepositoryLookup] = [:]
        for start in stride(from: 0, to: queried.count, by: batchSize) {
            let batch = Array(queried[start..<min(start + batchSize, queried.count)])
            let data = try host.graphQL(query: query(for: batch.compactMap { coordinates[$0] }))
            let decoded = try decodeBatch(data, count: batch.count)
            for (offset, index) in batch.enumerated() {
                nodes[index] = decoded[offset]
            }
        }
        return nodes
    }

    /// The lookups of one batch response, by alias position: a `NOT_FOUND` alias is not found, a
    /// `FORBIDDEN` one inaccessible. Any other error, or a null alias without one, stops the frame
    /// rather than miscounting.
    static func decodeBatch(_ data: Data, count: Int) throws -> [RepositoryLookup] {
        let response: GraphQLResponse<[String: RepositoryNode?]>
        do {
            response = try JSONDecoder().decode(GraphQLResponse<[String: RepositoryNode?]>.self, from: data)
        } catch {
            throw CorpusError.host("a GraphQL batch response does not decode: \(error)")
        }
        let errors = response.errors ?? []
        let notFound = Set(errors.filter { $0.type == "NOT_FOUND" }.compactMap(\.path.first))
        let forbidden = Set(errors.filter { $0.type == "FORBIDDEN" }.compactMap(\.path.first))
        if let other = errors.first(where: { !["NOT_FOUND", "FORBIDDEN"].contains($0.type) }) {
            throw CorpusError.host("GraphQL error \(other.type ?? "without a type"): \(other.message)")
        }
        guard let payload = response.data else {
            throw CorpusError.host("a GraphQL batch response has no data")
        }
        return try (0..<count).map { index in
            let alias = "r\(index)"
            if case let node?? = payload[alias] {
                return .found(node)
            }
            if notFound.contains(alias) {
                return .notFound
            }
            guard forbidden.contains(alias) else {
                throw CorpusError.host("GraphQL alias \(alias) is null without a NOT_FOUND or FORBIDDEN error")
            }
            return .inaccessible
        }
    }

    private static func repo(
        url: String,
        lookup: RepositoryLookup,
        seen: inout Set<Int>,
        assigner: SplitAssigner
    ) -> FrameRepo {
        let node: RepositoryNode
        switch lookup {
        case .found(let found):
            node = found

        case .notFound:
            return FrameRepo(url: url, status: .excluded, exclusion: .notFound)

        case .inaccessible:
            return FrameRepo(url: url, status: .excluded, exclusion: .inaccessible)
        }
        var repo = FrameRepo(
            url: url,
            databaseId: node.databaseId,
            nameWithOwner: node.nameWithOwner,
            defaultBranch: node.defaultBranchRef?.name,
            defaultBranchOid: node.defaultBranchRef?.target?["oid"],
            status: .excluded,
            mergedPrTotal: node.pullRequests.totalCount
        )
        repo.exclusion = exclusion(of: node, seen: &seen)
        guard repo.exclusion == nil else {
            return repo
        }
        repo.status = .eligible
        let names = [node.nameWithOwner] + (RepositoryCoordinates(url: url).map { [$0.nameWithOwner] } ?? [])
        let assignment = assigner.assign(databaseId: node.databaseId, names: names)
        repo.split = assignment.split
        repo.splitReason = assignment.reason
        return repo
    }

    private static func exclusion(of node: RepositoryNode, seen: inout Set<Int>) -> RepoExclusion? {
        guard seen.insert(node.databaseId).inserted else {
            return .duplicate
        }
        if node.isArchived {
            return .archived
        }
        if node.isFork {
            return .fork
        }
        if node.isMirror {
            return .mirror
        }
        return node.defaultBranchRef == nil ? .noDefaultBranch : nil
    }
}
