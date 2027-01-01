import Foundation
import TDReviewCore
@testable import TDReviewCorpus
import Testing

@Suite("E107: what the corpus subcommands print, and where the corpus lives")
struct CommandSummaryTests {
    private static func entry(_ name: String, opened: Bool = false) -> LedgerEntry {
        LedgerEntry(
            name: name,
            split: .tuning,
            seed: "seed|\(name)",
            repos: 2,
            perRepo: 3,
            asOf: CorpusFixtures.asOf,
            frameSha256: String(repeating: "f", count: 64),
            revidCommit: String(repeating: "a", count: 40),
            revidDirty: false,
            ruleTable: "0123456789ab",
            opened: opened,
            openedRevidCommit: opened ? String(repeating: "f", count: 40) : nil
        )
    }

    private static let build = BuildDocument(
        name: "d1",
        identity: CorpusFixtures.identity,
        toolchainLine: "Apple Swift version 6.4",
        revidVersion: "0.1.0-dev",
        revidBinarySha256: String(repeating: "e", count: 64),
        revidConfigSha256: String(repeating: "f", count: 64),
        prs: [
            BuildEntry(id: "o/r#1", status: .builds),
            BuildEntry(id: "o/r#2", status: .headBroken, causeHead: .platform),
            BuildEntry(
                id: "o/r#3", status: .bothBroken, causeBase: .dependencyResolution, causeHead: .dependencyResolution
            ),
        ]
    )

    @Test("The ledger lists each draw in creation order with its pull-request count and opening")
    func ledger() throws {
        let directory = try CorpusTemporaryDirectory()
        defer { directory.remove() }
        let store = directory.store
        try store.writeDraw(ScreenFixtures.draw("b-draw", prs: [ScreenFixtures.drawn(1, merge: "m")]))
        let ledger = Ledger(draws: [Self.entry("b-draw"), Self.entry("a-eval", opened: true)])
        let lines = try CommandSummary.ledger(ledger, store: store)
        #expect(lines == [
            "name    split   m  k  prs  opened",
            "b-draw  tuning  2  3  1    no",
            "a-eval  tuning  2  3  -    yes (TD-Review ffffffffffff)",
        ])
        #expect(try CommandSummary.ledger(Ledger(), store: store) == ["no draws in \(store.ledgerURL.path)"])
    }

    @Test("A corpus directory that does not exist is a missing input, an empty existing one has no draws")
    func missingCorpusDirectory() throws {
        let directory = try CorpusTemporaryDirectory()
        defer { directory.remove() }
        let missing = CorpusStore(root: directory.url.appendingPathComponent("does-not-exist", isDirectory: true))
        #expect(throws: CorpusError.missingInput("no corpus directory at \(missing.root.path)")) {
            try missing.requireRoot()
        }
        try directory.store.requireRoot()
        #expect(try directory.store.readLedger().draws.isEmpty)
    }

    @Test("Screen and build counts follow the enums' order, zeros included, and causes per side")
    func counts() {
        let store = CorpusStore(root: URL(fileURLWithPath: "/corpus"))
        let screen = ScreenDocument(name: "d1", identity: CorpusFixtures.identity, prs: [
            ScreenEntry(id: "o/r#2", status: .noManifest),
            ScreenEntry(id: "o/r#1", status: .missingCommit),
            ScreenEntry(id: "o/s#3", status: .notFetched),
            ScreenEntry(id: "o/s#4", status: .notFetched),
        ])
        #expect(CommandSummary.screen(screen, store: store) == [
            "screen d1: screened 0, no-manifest 1, missing-commit 1, not-fetched 2, error 0",
            "not fetched, so not screened (run corpus fetch, then corpus screen again): o/s#3, o/s#4",
            "wrote draws/d1/screen.json and draws/d1/sheet.tsv",
        ])
        #expect(CommandSummary.build(Self.build, store: store) == [
            "build d1: not-run 0, builds 1, builds-with-repair 0, base-broken 0, head-broken 1, both-broken 1, "
                + "infra 0, tool-error 0",
            "causes (base): dependency-resolution 1",
            "causes (head): dependency-resolution 1, platform 1",
            "wrote draws/d1/build.json, draws/d1/build-timing.json and draws/d1/sheet.tsv",
        ])
    }

    @Test("A replay names the first line that differs, or says the bytes are identical")
    func replay() {
        let recorded = Data("{\n  \"k\" : 2,\n  \"m\" : 1\n}\n".utf8)
        let same = DrawReplay(name: "d1", matches: true, recomputed: recorded)
        #expect(CommandSummary.replay(same, recorded: recorded) == [
            "draw d1: the recomputed draw.json is byte-identical to the committed one",
        ])
        let other = DrawReplay(name: "d1", matches: false, recomputed: Data("{\n  \"k\" : 3,\n".utf8))
        #expect(CommandSummary.replay(other, recorded: recorded) == [
            "draw d1: the recomputed draw.json differs from the committed one at line 2",
            "  committed:    \"k\" : 2,",
            "  recomputed:   \"k\" : 3,",
        ])
        let shorter = DrawReplay(name: "d1", matches: false, recomputed: Data("{\n".utf8))
        #expect(CommandSummary.replay(shorter, recorded: Data("{\n  \"k\" : 2\n".utf8)).last
            == "  recomputed: (end of file)")
        let swapped = DrawReplay(name: "d1", matches: false, recomputed: recorded, frameMatches: false)
        #expect(CommandSummary.replay(swapped, recorded: recorded) == [
            "draw d1: the frame differs from the one its ledger entry recorded (the frame is frozen once a draw "
                + "exists)",
        ])
    }

    @Test("The frame summary counts every exclusion reason and the split, and every line passes the deny list")
    func frameAndDenyList() {
        let store = CorpusStore(root: URL(fileURLWithPath: "/corpus"))
        var excluded = CorpusFixtures.repo(3)
        excluded.status = .excluded
        excluded.exclusion = .fork
        excluded.split = nil
        excluded.splitReason = nil
        let frame = CorpusFixtures.frame([CorpusFixtures.repo(1), CorpusFixtures.repo(2, split: .tuning), excluded])
        let lines = CommandSummary.frame(frame, store: store)
        #expect(lines[2] == "eligible 2, excluded 1 (not-found 0, duplicate 0, archived 0, fork 1, mirror 0, "
            + "no-default-branch 0, inaccessible 0)")
        #expect(lines[3] == "split: tuning 1, evaluation 1 (contamination 0)")
        #expect(lines[4] == "wrote frame.json and frame-repos.jsonl")
        let fetch = FetchReport(name: "d1", repositories: [
            FetchedRepository(
                databaseId: 1, nameWithOwner: "o/r", action: .fetched, detail: nil,
                pullRequests: [
                    FetchedPullRequest(id: "o/r#1", pullRef: true, missingCommits: ["abc"]),
                ]
            ),
        ])
        #expect(CommandSummary.fetch(fetch).last
            == "fetch d1: 1 repositories, 1 pull requests, 1 with objects the remote does not have")
        let draw = ScreenFixtures.draw("d1", prs: [ScreenFixtures.drawn(1, merge: "m")])
        let all = lines + CommandSummary.fetch(fetch) + CommandSummary.draw(draw, store: store)
            + CommandSummary.build(Self.build, store: store) + CommandSummary.sheet("d1", rows: 1, store: store)
        for line in all {
            #expect(DenyList.violations(in: line).isEmpty, "\(line)")
        }
    }

    @Test("What a fetch could not get is counted apart from missing objects, by name, and exits 3")
    func unfetched() {
        let failed = FetchedRepository(
            databaseId: 2, nameWithOwner: "o/down", action: .failed, detail: "git clone failed (exit 128)",
            pullRequests: [FetchedPullRequest(id: "o/down#1"), FetchedPullRequest(id: "o/down#2")]
        )
        let partial = FetchedRepository(
            databaseId: 1, nameWithOwner: "o/r", action: .cloned, detail: nil,
            pullRequests: [
                FetchedPullRequest(
                    id: "o/r#3", pullRef: true, missingCommits: ["abc"], unfetched: ["def"], detail: "fatal: early EOF"
                ),
                FetchedPullRequest(id: "o/r#4", pullRef: true),
            ]
        )
        let report = FetchReport(name: "d1", repositories: [partial, failed])
        #expect(report.exitStatus == .partial)
        let lines = CommandSummary.fetch(report)
        #expect(lines == [
            "o/r (1): cloned, 2 of 2 pull-request heads fetched",
            "  o/r#3: missing abc",
            "  o/r#3: not fetched def: fatal: early EOF",
            "o/down (2): failed, 0 of 2 pull-request heads fetched: git clone failed (exit 128)",
            "fetch d1: 2 repositories, 4 pull requests, 1 with objects the remote does not have",
            "not fetched: 1 of the repositories, with 2 pull requests: o/down",
            "not fetched in full: 1 of the other repositories' pull requests: o/r#3",
            "run corpus fetch again before corpus screen: nothing says whether the remote has what was not fetched",
        ])
        #expect(FetchReport(name: "d1", repositories: [failed]).exitStatus == .partial)
        #expect(FetchReport(name: "d1", repositories: [partial]).exitStatus == .partial)
        for line in lines {
            #expect(DenyList.violations(in: line).isEmpty, "\(line)")
        }
    }

    @Test("--corpus is made absolute against the current directory; the default is docs/corpus of its repository")
    func location() throws {
        let explicit = try CorpusLocation.resolve(explicit: "data/../corpus", currentDirectory: "/work/repo")
        #expect(explicit.path == "/work/repo/corpus")
        #expect(try CorpusLocation.resolve(explicit: "/abs/corpus", currentDirectory: "/work").path == "/abs/corpus")
        #expect(throws: CorpusError.self) {
            try CorpusLocation.resolve(explicit: "", currentDirectory: "/work")
        }
        var root = URL(fileURLWithPath: #filePath)
        for _ in 0..<3 {
            root = root.deletingLastPathComponent()
        }
        let nested = root.appendingPathComponent("Sources/TDReviewCorpus").path
        let resolved = try CorpusLocation.resolve(explicit: nil, currentDirectory: nested)
        let repository = try GitRepository.discover(containing: root.path)
        #expect(resolved.path == repository.root + "/docs/corpus")
    }

    @Test("Outside any git repository there is no default corpus")
    func noRepository() throws {
        let outside = FileManager.default.temporaryDirectory
            .appendingPathComponent("td-review-corpus-norepo-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: outside, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: outside) }
        guard (try? GitRepository.discover(containing: outside.path)) == nil else {
            return
        }
        #expect(throws: CorpusError.self) {
            try CorpusLocation.resolve(explicit: nil, currentDirectory: outside.path)
        }
    }
}
