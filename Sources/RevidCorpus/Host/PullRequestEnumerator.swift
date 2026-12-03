import Foundation

/// A repository's merged pull requests, page by page (`pullRequests(states: MERGED, first: 100,
/// after:)`, oldest first), reduced to `prs/<database_id>.json`: in-window pull requests with their
/// ordinary flag or exclusion (``OrdinaryRules``), out-of-window ones only counted. Titles never
/// leave this type.
public enum PullRequestEnumerator {
    /// Pull requests per page.
    public static let pageSize = 100

    /// Fetches every merged pull request of `repository` (an eligible frame repository) and reduces them.
    /// A repository GitHub no longer resolves or refuses access to, or that now resolves to another
    /// `databaseId`, throws ``RepositoryUnreachable``; any other failure throws ``CorpusError/host(_:)``.
    public static func fetch(
        repository: FrameRepo,
        window: CorpusWindow,
        asOf: CorpusDay,
        host: any CorpusHost
    ) throws -> PullRequestFile {
        guard let databaseId = repository.databaseId, let nameWithOwner = repository.nameWithOwner,
              let slash = nameWithOwner.firstIndex(of: "/") else {
            throw CorpusError.invalidInput("\(repository.url) has no repository identity in the frame")
        }
        let owner = String(nameWithOwner[..<slash])
        let name = String(nameWithOwner[nameWithOwner.index(after: slash)...])
        var nodes: [PullRequestNode] = []
        var cursor: String?
        repeat {
            let page = try page(from: try host.graphQL(query: query(owner: owner, name: name, after: cursor)))
            guard page.databaseId == databaseId else {
                throw RepositoryUnreachable(
                    reason: .identityChanged,
                    detail: "\(nameWithOwner) now resolves to repository \(page.databaseId), not \(databaseId)"
                )
            }
            nodes += page.nodes
            cursor = page.hasNextPage ? page.endCursor : nil
            if page.hasNextPage, cursor == nil {
                throw CorpusError.host("\(nameWithOwner): a page says more follow but gives no cursor")
            }
        } while cursor != nil
        return try file(repository: repository, nodes: nodes, window: window, asOf: asOf)
    }

    /// The query for one page.
    static func query(owner: String, name: String, after cursor: String?) -> String {
        let after = cursor.map { ", after: \(GraphQLLiteral.string($0))" } ?? ""
        return """
            query {
              repository(owner: \(GraphQLLiteral.string(owner)), name: \(GraphQLLiteral.string(name))) {
                databaseId
                pullRequests(states: MERGED, first: \(pageSize)\(after), orderBy: {field: CREATED_AT, direction: ASC}) {
                  totalCount
                  pageInfo { hasNextPage endCursor }
                  nodes { \(PullRequestNode.selection) }
                }
              }
            }
            """
    }

    /// One page of a response body. A null `repository` whose errors are all `NOT_FOUND` or `FORBIDDEN`
    /// throws ``RepositoryUnreachable`` (`inaccessible` when any is `FORBIDDEN`, else `not-found`); any
    /// other GraphQL error stops the enumeration as a host error.
    static func page(from data: Data) throws -> PullRequestPage {
        let response: GraphQLResponse<PullRequestPage.Payload>
        do {
            response = try JSONDecoder().decode(GraphQLResponse<PullRequestPage.Payload>.self, from: data)
        } catch {
            throw CorpusError.host("a pull-request page does not decode: \(error)")
        }
        let errors = response.errors ?? []
        if response.data?.repository == nil, !errors.isEmpty,
           errors.allSatisfy({ $0.type == "NOT_FOUND" || $0.type == "FORBIDDEN" }) {
            let forbidden = errors.contains { $0.type == "FORBIDDEN" }
            throw RepositoryUnreachable(reason: forbidden ? .inaccessible : .notFound, detail: errors[0].message)
        }
        if let error = errors.first {
            throw CorpusError.host("GraphQL error \(error.type ?? "without a type"): \(error.message)")
        }
        guard let repository = response.data?.repository else {
            throw CorpusError.host("a pull-request page has no repository")
        }
        let connection = repository.pullRequests
        return PullRequestPage(
            databaseId: repository.databaseId,
            nodes: connection.nodes,
            hasNextPage: connection.pageInfo.hasNextPage,
            endCursor: connection.pageInfo.endCursor
        )
    }

    /// `prs/<database_id>.json` for `nodes`: in-window pull requests sorted by number, the rest counted.
    public static func file(
        repository: FrameRepo,
        nodes: [PullRequestNode],
        window: CorpusWindow,
        asOf: CorpusDay
    ) throws -> PullRequestFile {
        guard let databaseId = repository.databaseId, let nameWithOwner = repository.nameWithOwner,
              let defaultBranch = repository.defaultBranch else {
            throw CorpusError.invalidInput("\(repository.url) is not an eligible frame repository")
        }
        var records: [PullRequestRecord] = []
        var merged = 0
        var outside = 0
        for node in nodes {
            guard let mergedAt = node.mergedAt else {
                continue
            }
            guard let day = CorpusDay.ofTimestamp(mergedAt) else {
                throw CorpusError.host("\(nameWithOwner)#\(node.number): mergedAt \(mergedAt) does not parse")
            }
            merged += 1
            guard window.contains(day) else {
                outside += 1
                continue
            }
            records.append(record(node, mergedAt: mergedAt, day: day, defaultBranch: defaultBranch))
        }
        return PullRequestFile(
            databaseId: databaseId,
            nameWithOwner: nameWithOwner,
            defaultBranch: defaultBranch,
            asOf: asOf,
            windowStart: window.start,
            windowEnd: window.end,
            fetchedMergedTotal: merged,
            outsideWindowCount: outside,
            prs: records.sorted { $0.number < $1.number }
        )
    }

    /// `prs/<database_id>.json` for a selected repository that could not be enumerated: the frame's
    /// identity and window, no pull requests, zero counts and the reason.
    public static func unavailableFile(
        repository: FrameRepo,
        window: CorpusWindow,
        asOf: CorpusDay,
        reason: PullRequestUnavailability
    ) throws -> PullRequestFile {
        var file = try file(repository: repository, nodes: [], window: window, asOf: asOf)
        file.unavailable = reason
        return file
    }

    private static func record(
        _ node: PullRequestNode,
        mergedAt: String,
        day: CorpusDay,
        defaultBranch: String
    ) -> PullRequestRecord {
        let exclusion = OrdinaryRules.exclusion(of: node, defaultBranch: defaultBranch)
        return PullRequestRecord(
            number: node.number,
            mergedAt: mergedAt,
            mergedDay: day,
            baseRef: node.baseRefName,
            baseRefOid: node.baseRefOid,
            headRefOid: node.headRefOid,
            mergeCommit: node.mergeCommit?.oid,
            mergeParents: node.mergeParents,
            commitCount: node.commits.totalCount,
            authorKind: OrdinaryRules.authorKind(of: node.author),
            ordinary: exclusion == nil,
            exclusion: exclusion
        )
    }
}
