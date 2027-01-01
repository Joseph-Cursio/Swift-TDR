import Foundation
import TDReviewCore
@testable import TDReviewCorpus
import Testing

@Suite("Corpus steps: frame, draw and replay against a fake host", .serialized)
struct CorpusOperationsTests {
    static let commit = String(repeating: "e", count: 40)
    static let names = ["alpha/one", "beta/two", "gamma/three", "delta/four"]

    static let packages = Data(
        ("[" + names.map { "\"https://github.com/\($0).git\"" }.joined(separator: ",") + "]").utf8
    )

    /// The fake host; `special` answers the pull-request pages of the repositories it names instead.
    static func host(special: [String: () throws -> Data] = [:]) -> FakeCorpusHost {
        let raw = [
            "repos/SwiftPackageIndex/PackageList/commits/main": Data((commit + "\n").utf8),
            "repos/SwiftPackageIndex/PackageList/contents/packages.json?ref=\(commit)": packages,
        ]
        return FakeCorpusHost(raw: raw) { query in
            if query.contains("pullRequests(states: MERGED, first:") {
                if let name = special.keys.sorted().first(where: { query.contains(coordinates($0)) }),
                   let answer = special[name] {
                    return try answer()
                }
                return try pullRequestPage(for: query)
            }
            let sorted = names.sorted()
            let nodes = Dictionary(uniqueKeysWithValues: sorted.enumerated().map { index, name in
                ("r\(index)", CorpusFixtures.repositoryNode(index + 1, name) as Any)
            })
            return try CorpusFixtures.json(["data": nodes])
        }
    }

    /// The GraphQL arguments naming `name`.
    static func coordinates(_ name: String) -> String {
        let parts = name.split(separator: "/")
        return "owner: \"\(parts[0])\", name: \"\(parts[1])\""
    }

    static func pullRequestPage(for query: String) throws -> Data {
        let sorted = names.sorted()
        guard let index = sorted.firstIndex(where: { name in
            let parts = name.split(separator: "/")
            return query.contains("owner: \"\(parts[0])\", name: \"\(parts[1])\"")
        }) else {
            throw CorpusError.host("unknown repository in query")
        }
        let nodes = (1...4).map { CorpusFixtures.pullRequestNode($0 + 10 * index) }
            + [CorpusFixtures.pullRequestNode(99, author: ["__typename": "Bot", "login": "x"])]
        return try CorpusFixtures.page(databaseId: index + 1, nodes: nodes)
    }

    func framed(
        special: [String: () throws -> Data] = [:]
    ) throws -> (CorpusTemporaryDirectory, FakeCorpusHost) {
        let directory = try CorpusTemporaryDirectory(contamination: ["gamma/three"])
        let host = Self.host(special: special)
        try CorpusOperations.buildFrame(
            FrameRequest(asOf: CorpusFixtures.asOf, tuningPermille: 0),
            host: host,
            store: directory.store,
            identity: CorpusFixtures.identity
        )
        return (directory, host)
    }

    @Test("frame resolves the package list's main commit, records its bytes' hash and writes both files")
    func frame() throws {
        let (directory, host) = try framed()
        defer { directory.remove() }
        let header = try directory.store.readFrame()
        #expect(header.packagelistCommit == Self.commit)
        #expect(header.packagesSha256 == ContentHash.sha256(Self.packages))
        #expect(header.seed == "PackageList@\(Self.commit)")
        #expect(header.counts.bySplit == ["tuning": 1, "evaluation": 3])
        let expected = Self.names.map { "https://github.com/\($0).git" }.sorted()
        #expect(try directory.store.readFrameRepos().map(\.url) == expected)
        #expect(host.rawRequests.count == 2)
    }

    @Test("frame refuses to replace a frame without --force, and refuses once a draw exists")
    func frameRefusals() throws {
        let (directory, host) = try framed()
        defer { directory.remove() }
        let request = FrameRequest(asOf: CorpusFixtures.asOf, tuningPermille: 0)
        #expect(throws: CorpusError.self) {
            try CorpusOperations.buildFrame(
                request, host: host, store: directory.store, identity: CorpusFixtures.identity
            )
        }
        var forced = request
        forced.force = true
        try CorpusOperations.buildFrame(forced, host: host, store: directory.store, identity: CorpusFixtures.identity)
        try CorpusOperations.makeDraw(
            DrawRequest(name: "m1", split: .evaluation, repos: 2, perRepo: 2),
            host: host, store: directory.store, identity: CorpusFixtures.identity
        )
        #expect(throws: CorpusError.self) {
            try CorpusOperations.buildFrame(
                forced, host: host, store: directory.store, identity: CorpusFixtures.identity
            )
        }
    }

    @Test("draw fetches the selected repositories' PRs, writes draw, sheet and ledger, and replays byte for byte")
    func drawAndReplay() throws {
        let (directory, host) = try framed()
        defer { directory.remove() }
        let store = directory.store
        let draw = try CorpusOperations.makeDraw(
            DrawRequest(name: "m1", split: .evaluation, repos: 2, perRepo: 3),
            host: host, store: store, identity: CorpusFixtures.identity
        )
        #expect(draw.repos.count == 2)
        #expect(draw.prs.count == 6)
        #expect(draw.prs.allSatisfy { $0.number != 99 })
        #expect(draw.seed == "PackageList@\(Self.commit)|m1")
        for repo in draw.repos {
            #expect(try store.readPullRequests(databaseId: repo.databaseId) != nil)
        }
        #expect(store.exists(store.drawFile("m1", "sheet.tsv")))
        #expect(try store.readLedger().draws.map(\.name) == ["m1"])
        #expect(try CorpusOperations.replayDraw("m1", store: store).matches)

        let second = try CorpusOperations.makeDraw(
            DrawRequest(name: "m2", split: .evaluation, repos: 3, perRepo: 4),
            host: host, store: store, identity: CorpusFixtures.identity
        )
        #expect(Set(second.prs.map(\.id)).isDisjoint(with: draw.prs.map(\.id)))
        #expect(try CorpusOperations.replayDraw("m2", store: store).matches)
    }

    @Test("Replay reports a changed draw.json, and a used name is refused")
    func replayMismatch() throws {
        let (directory, host) = try framed()
        defer { directory.remove() }
        let store = directory.store
        let request = DrawRequest(name: "m1", split: .evaluation, repos: 1, perRepo: 1)
        try CorpusOperations.makeDraw(request, host: host, store: store, identity: CorpusFixtures.identity)
        #expect(throws: CorpusError.self) {
            try CorpusOperations.makeDraw(request, host: host, store: store, identity: CorpusFixtures.identity)
        }
        let url = store.drawFile("m1", "draw.json")
        var bytes = try Data(contentsOf: url)
        bytes.append(0x0A)
        try bytes.write(to: url)
        #expect(try !CorpusOperations.replayDraw("m1", store: store).matches)
    }

    @Test("Offline, a selected repository without its PR file is a missing input")
    func offlineMissing() throws {
        let (directory, _) = try framed()
        defer { directory.remove() }
        #expect(throws: CorpusError.self) {
            try CorpusOperations.makeDraw(
                DrawRequest(name: "m1", split: .evaluation, repos: 1, perRepo: 1),
                host: nil, store: directory.store, identity: CorpusFixtures.identity
            )
        }
        #expect(try directory.store.readLedger().draws.isEmpty)
    }
}
