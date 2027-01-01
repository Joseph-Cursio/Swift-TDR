import Foundation
@testable import TDReviewCorpus
import Testing

@Suite("§13.3: the frame screens every package-list URL and counts every exclusion")
struct FrameBuilderTests {
    private let settings = FrameSettings(
        packagelistCommit: String(repeating: "b", count: 40),
        packagesSha256: String(repeating: "c", count: 64),
        asOf: CorpusFixtures.asOf,
        windowDays: 730,
        seed: "PackageList@test",
        tuningPermille: 0,
        contamination: ["apple/swift-algorithms"]
    )

    private let urls = [
        "https://github.com/apple/swift-algorithms.git",
        "https://github.com/old/name.git",
        "https://github.com/gone/away.git",
        "https://github.com/Dup/Repo.git",
        "https://github.com/dup/repo",
        "https://github.com/a/archived.git",
        "https://github.com/a/fork.git",
        "https://github.com/a/mirror.git",
        "https://github.com/a/empty.git",
        "https://gitlab.com/x/y.git",
    ]

    /// The aliases in the order the builder queries them: sorted URLs, the unparsable one skipped.
    private func cannedBatch() throws -> Data {
        let nodes: [String: Any] = [
            "r0": CorpusFixtures.repositoryNode(1, "Dup/Repo"),
            "r1": CorpusFixtures.repositoryNode(2, "a/archived", archived: true),
            "r2": CorpusFixtures.repositoryNode(3, "a/empty", defaultBranch: nil),
            "r3": CorpusFixtures.repositoryNode(4, "a/fork", fork: true),
            "r4": CorpusFixtures.repositoryNode(5, "a/mirror", mirror: true),
            "r5": CorpusFixtures.repositoryNode(6, "apple/swift-algorithms"),
            "r6": CorpusFixtures.repositoryNode(1, "Dup/Repo"),
            "r7": NSNull(),
            "r8": CorpusFixtures.repositoryNode(7, "new/name"),
        ]
        let errors: [[String: Any]] = [
            [
                "type": "NOT_FOUND", "path": ["r7"],
                "message": "Could not resolve to a Repository with the name 'gone/away'.",
            ],
        ]
        return try CorpusFixtures.json(["data": nodes, "errors": errors])
    }

    private func build() throws -> (CorpusFrame, FakeCorpusHost) {
        let batch = try cannedBatch()
        let host = FakeCorpusHost { _ in batch }
        let frame = try FrameBuilder.build(
            urls: urls, settings: settings, identity: CorpusFixtures.identity, host: host
        )
        return (frame, host)
    }

    private func repo(_ url: String, in frame: CorpusFrame) -> FrameRepo? {
        frame.repos.first { $0.url == url }
    }

    @Test("Not-found, renamed and duplicate URLs each get their record")
    func identities() throws {
        let (frame, host) = try build()
        #expect(host.queries.count == 1)
        #expect(frame.repos.map(\.url) == urls.sorted())
        #expect(repo("https://github.com/gone/away.git", in: frame)?.exclusion == .notFound)
        #expect(repo("https://github.com/gone/away.git", in: frame)?.databaseId == nil)
        #expect(repo("https://gitlab.com/x/y.git", in: frame)?.exclusion == .notFound)
        let renamed = repo("https://github.com/old/name.git", in: frame)
        #expect(renamed?.nameWithOwner == "new/name")
        #expect(renamed?.status == .eligible)
        #expect(repo("https://github.com/Dup/Repo.git", in: frame)?.status == .eligible)
        #expect(repo("https://github.com/dup/repo", in: frame)?.exclusion == .duplicate)
        #expect(repo("https://github.com/dup/repo", in: frame)?.databaseId == 1)
    }

    @Test("Archived, fork, mirror and branchless repositories are excluded, not dropped")
    func exclusions() throws {
        let (frame, _) = try build()
        #expect(repo("https://github.com/a/archived.git", in: frame)?.exclusion == .archived)
        #expect(repo("https://github.com/a/fork.git", in: frame)?.exclusion == .fork)
        #expect(repo("https://github.com/a/mirror.git", in: frame)?.exclusion == .mirror)
        #expect(repo("https://github.com/a/empty.git", in: frame)?.exclusion == .noDefaultBranch)
        #expect(frame.repos.count == urls.count)
        #expect(frame.repos.allSatisfy { ($0.status == .excluded) == ($0.exclusion != nil) })
        #expect(frame.repos.allSatisfy { ($0.status == .eligible) == ($0.split != nil) })
    }

    @Test("Counts cover every URL by status, reason and split, and the contamination count")
    func counts() throws {
        let (frame, _) = try build()
        let counts = frame.header.counts
        #expect(counts.byStatus == ["eligible": 3, "excluded": 7])
        #expect(counts.byExclusion == [
            "not-found": 2, "duplicate": 1, "archived": 1, "fork": 1, "mirror": 1, "no-default-branch": 1,
            "inaccessible": 0,
        ])
        #expect(counts.bySplit == ["tuning": 1, "evaluation": 2])
        #expect(counts.contamination == 1)
        #expect(repo("https://github.com/apple/swift-algorithms.git", in: frame)?.splitReason == .contamination)
        #expect(frame.header.windowStart.description == "2024-12-01")
        #expect(frame.header.urlCount == 10)
    }

    @Test("URLs are queried in batches of 25 aliases")
    func batches() throws {
        let many = (0..<30).map { "https://github.com/o/r\($0)" }
        let host = FakeCorpusHost { query in
            let count = query.components(separatedBy: "repository(").count - 1
            let nodes = Dictionary(uniqueKeysWithValues: (0..<count).map { index in
                ("r\(index)", CorpusFixtures.repositoryNode(index + 1_000 * count, "o/r\(index)") as Any)
            })
            return try CorpusFixtures.json(["data": nodes])
        }
        let frame = try FrameBuilder.build(
            urls: many, settings: settings, identity: CorpusFixtures.identity, host: host
        )
        #expect(host.queries.count == 2)
        #expect(host.queries[0].components(separatedBy: "repository(").count - 1 == 25)
        #expect(host.queries[1].components(separatedBy: "repository(").count - 1 == 5)
        #expect(frame.repos.count == 30)
    }

    @Test("A FORBIDDEN alias is the counted exclusion inaccessible, not a stopped frame")
    func forbidden() throws {
        let body = try CorpusFixtures.json([
            "data": ["r0": NSNull(), "r1": CorpusFixtures.repositoryNode(5, "c/d")],
            "errors": [["type": "FORBIDDEN", "path": ["r0"], "message": "Resource protected by organization SAML"]],
        ])
        let host = FakeCorpusHost { _ in body }
        let frame = try FrameBuilder.build(
            urls: ["https://github.com/a/b", "https://github.com/c/d"], settings: settings,
            identity: CorpusFixtures.identity, host: host
        )
        #expect(frame.repos.map(\.exclusion) == [.inaccessible, nil])
        #expect(frame.header.counts.byExclusion["inaccessible"] == 1)
    }

    @Test("An error other than NOT_FOUND or FORBIDDEN stops the frame")
    func otherError() throws {
        let body = try CorpusFixtures.json([
            "data": ["r0": NSNull()],
            "errors": [["type": "INTERNAL", "path": ["r0"], "message": "no"]],
        ])
        let host = FakeCorpusHost { _ in body }
        #expect(throws: CorpusError.self) {
            try FrameBuilder.build(
                urls: ["https://github.com/a/b"], settings: settings, identity: CorpusFixtures.identity, host: host
            )
        }
    }

    @Test("Owner and name are read from the URL, .git stripped, case kept; names are quoted for GraphQL")
    func coordinates() {
        #expect(RepositoryCoordinates(url: "https://github.com/Apple/Swift-Log.git") == RepositoryCoordinates(
            owner: "Apple", name: "Swift-Log"
        ))
        #expect(RepositoryCoordinates(url: "https://github.com/a/b/") == RepositoryCoordinates(owner: "a", name: "b"))
        #expect(RepositoryCoordinates(url: "https://github.com/a") == nil)
        #expect(RepositoryCoordinates(url: "https://github.com/a/b/c") == nil)
        let query = FrameBuilder.query(for: [RepositoryCoordinates(owner: "a\"b", name: "c\\d")])
        #expect(query.contains(#"owner: "a\"b""#))
        #expect(query.contains(#"name: "c\\d""#))
    }

    @Test("packages.json is read as a JSON array of strings")
    func packageList() throws {
        let data = Data(#"["https://github.com/b/b.git","https://github.com/a/a.git"]"#.utf8)
        let expected = ["https://github.com/a/a.git", "https://github.com/b/b.git"]
        #expect(try FrameBuilder.urls(fromPackageList: data) == expected)
        #expect(throws: CorpusError.self) { try FrameBuilder.urls(fromPackageList: Data("{}".utf8)) }
    }
}
