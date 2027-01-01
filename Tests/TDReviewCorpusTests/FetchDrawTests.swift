import Foundation
import TDReviewCore
@testable import TDReviewCorpus
import Testing

@Suite("corpus fetch: full clones, pull refs and submodule commits from a local origin (E13)")
struct FetchDrawTests {
    private static let databaseId = 77

    /// An origin whose `main` merged a two-commit `feature` (published as `refs/pull/1/head`).
    private static func origin() throws -> (fixture: CorpusGitFixture, pullRequest: DrawnPullRequest) {
        let origin = try CorpusGitFixture()
        try origin.commitFile("README.md", "base\n")
        try origin.git("checkout", "--quiet", "-b", "feature")
        try origin.commitFile("A.swift", "let a = 1\n")
        let feature = try origin.commitFile("B.swift", "let b = 2\n")
        try origin.git("checkout", "--quiet", "main")
        let moved = try origin.commitFile("C.swift", "let c = 3\n")
        try origin.git("merge", "--quiet", "--no-ff", "-m", "Merge pull request #1", "feature")
        let merge = try origin.git("rev-parse", "HEAD")
        try origin.git("update-ref", "refs/pull/1/head", feature)
        let pullRequest = ScreenFixtures.drawn(
            1, merge: merge, parents: [moved, feature], head: feature, commits: 2, databaseId: databaseId
        )
        return (origin, pullRequest)
    }

    private static func temporaryDirectory(_ label: String) -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("td-review-corpus-\(label)-\(UUID().uuidString)", isDirectory: true)
    }

    @Test("Clones, fetches the pull ref, then fetches again on a second run")
    func cloneThenFetch() throws {
        let (origin, pullRequest) = try Self.origin()
        defer { origin.remove() }
        let corpus = try CorpusTemporaryDirectory()
        defer { corpus.remove() }
        let clones = Self.temporaryDirectory("clones")
        defer { try? FileManager.default.removeItem(at: clones) }
        let gone = ScreenFixtures.drawn(
            2, merge: pullRequest.mergeCommit, parents: pullRequest.mergeParents,
            head: String(repeating: "3", count: 40), databaseId: Self.databaseId
        )
        try ScreenFixtures.record(ScreenFixtures.draw("d1", prs: [pullRequest, gone]), in: corpus.store)

        let report = try CorpusOperations.fetchDraw(
            "d1", clones: clones, store: corpus.store, git: CorpusGitFixture.corpusGit
        ) { _ in origin.path }
        let repository = try #require(report.repositories.first)
        #expect(repository.action == .cloned)
        #expect(repository.pullRequests.map(\.pullRef) == [true, false])
        #expect(repository.pullRequests[0].missingCommits.isEmpty)
        #expect(repository.pullRequests[1].missingCommits == [String(repeating: "3", count: 40)])
        #expect(report.pullRequestsMissingObjects.map(\.id) == [gone.id])
        #expect(report.unfetchedPullRequests.isEmpty)
        #expect(report.exitStatus == .completed)
        let clone = clones.appendingPathComponent(String(Self.databaseId)).path
        let git = CorpusGitFixture.corpusGit
        #expect(git.resolve(CorpusGit.pullRef(1), in: clone) == pullRequest.headRefOid)
        #expect(git.commitExists(pullRequest.mergeCommit, in: clone))

        let again = try CorpusOperations.fetchDraw(
            "d1", clones: clones, store: corpus.store, git: CorpusGitFixture.corpusGit
        ) { _ in origin.path }
        #expect(again.repositories.first?.action == .fetched)
        #expect(again.lines.first?.hasPrefix("owner/repo77 (77): fetched, 1 of 2 pull-request heads fetched") == true)
    }

    @Test("Submodule commits of the landed pair are fetched; an unreachable one is reported")
    func submodules() throws {
        let sub = try CorpusGitFixture()
        defer { sub.remove() }
        let first = try sub.commitFile("Sub.swift", "let sub = 1\n")
        let origin = try CorpusGitFixture()
        defer { origin.remove() }
        try origin.git("submodule", "add", "--quiet", sub.path, "Vendor/Sub")
        let base = try origin.commit("add the submodule")
        let second = try sub.commitFile("Sub.swift", "let sub = 2\n")
        let gone = String(repeating: "4", count: 40)
        try origin.git("config", "-f", ".gitmodules", "submodule.Gone.path", "Vendor/Gone")
        try origin.git("config", "-f", ".gitmodules", "submodule.Gone.url", "/nonexistent/td-review-corpus-gone")
        try origin.git("add", ".gitmodules")
        try origin.git("update-index", "--cacheinfo", "160000,\(second),Vendor/Sub")
        try origin.git("update-index", "--add", "--cacheinfo", "160000,\(gone),Vendor/Gone")
        try origin.git("commit", "--quiet", "-m", "bump the submodule (#3)")
        let merge = try origin.git("rev-parse", "HEAD")
        let corpus = try CorpusTemporaryDirectory()
        defer { corpus.remove() }
        let clones = Self.temporaryDirectory("clones")
        defer { try? FileManager.default.removeItem(at: clones) }
        let pullRequest = ScreenFixtures.drawn(3, merge: merge, parents: [base], head: merge, databaseId: 5)
        try ScreenFixtures.record(ScreenFixtures.draw("d2", prs: [pullRequest]), in: corpus.store)

        let report = try CorpusOperations.fetchDraw(
            "d2", clones: clones, store: corpus.store, git: CorpusGitFixture.corpusGit
        ) { _ in origin.path }
        let fetched = try #require(report.repositories.first?.pullRequests.first)
        #expect(fetched.missingSubmodules == ["Vendor/Gone@\(gone)"])
        #expect(fetched.unfetched.isEmpty)
        let submodule = clones.appendingPathComponent("5/Vendor/Sub").path
        #expect(CorpusGitFixture.corpusGit.commitExists(first, in: submodule))
        #expect(CorpusGitFixture.corpusGit.commitExists(second, in: submodule))
    }

    @Test("A clones directory inside the corpus's repository is refused and not created")
    func refusesInsideRepository() throws {
        let repository = try CorpusGitFixture()
        defer { repository.remove() }
        let corpus = CorpusStore(root: repository.root.appendingPathComponent("docs/corpus", isDirectory: true))
        try ScreenFixtures.record(ScreenFixtures.draw("d3", prs: []), in: corpus)
        let clones = repository.root.appendingPathComponent("clones", isDirectory: true)

        #expect {
            try CorpusOperations.fetchDraw("d3", clones: clones, store: corpus, git: CorpusGitFixture.corpusGit)
        } throws: { error in
            guard case CorpusError.refusal(let message) = error else {
                return false
            }
            return message.contains("clones are never committed")
        }
        #expect(!FileManager.default.fileExists(atPath: clones.path))
    }

    @Test("Relative submodule URLs resolve against the origin, one directory per ../")
    func relativeURLs() {
        let origin = "https://github.com/owner/repo.git"
        #expect(SubmoduleFetcher.resolve("../other.git", against: origin) == "https://github.com/owner/other.git")
        #expect(SubmoduleFetcher.resolve("../../x/y.git", against: origin) == "https://github.com/x/y.git")
        #expect(SubmoduleFetcher.resolve("./sub", against: origin) == "https://github.com/owner/repo.git/sub")
        #expect(SubmoduleFetcher.resolve("../../../y.git", against: origin) == nil)
        #expect(SubmoduleFetcher.resolve("../y.git", against: nil) == nil)
        let absolute = "https://example.invalid/z.git"
        #expect(SubmoduleFetcher.resolve(absolute, against: nil) == absolute)
        let scp = SubmoduleFetcher.resolve("../b.git", against: "git@github.com:owner/a.git")
        #expect(scp == "git@github.com:owner/b.git")
    }

    /// Whether `error` is a refusal saying clones are never committed.
    private static func isClonesRefusal(_ error: any Error) -> Bool {
        guard case CorpusError.refusal(let message) = error else {
            return false
        }
        return message.contains("clones are never committed")
    }

    @Test("A clones directory inside another git work tree is refused, the corpus outside any repository")
    func refusesInsideOtherWorkTree() throws {
        let workTree = try CorpusGitFixture()
        defer { workTree.remove() }
        let corpus = try CorpusTemporaryDirectory()
        defer { corpus.remove() }
        try ScreenFixtures.record(ScreenFixtures.draw("d4", prs: []), in: corpus.store)
        let clones = workTree.root.appendingPathComponent("nested/clones", isDirectory: true)

        #expect {
            try CorpusOperations.fetchDraw("d4", clones: clones, store: corpus.store, git: CorpusGitFixture.corpusGit)
        } throws: { Self.isClonesRefusal($0) }
        #expect(!FileManager.default.fileExists(atPath: clones.deletingLastPathComponent().path))
    }

    @Test("A clones directory in a second repository is refused when the corpus sits in a first one")
    func refusesInsideSecondRepository() throws {
        let first = try CorpusGitFixture()
        defer { first.remove() }
        let second = try CorpusGitFixture()
        defer { second.remove() }
        let corpus = CorpusStore(root: first.root.appendingPathComponent("docs/corpus", isDirectory: true))
        try ScreenFixtures.record(ScreenFixtures.draw("d5", prs: []), in: corpus)
        let clones = second.root.appendingPathComponent("clones", isDirectory: true)

        #expect {
            try CorpusOperations.fetchDraw("d5", clones: clones, store: corpus, git: CorpusGitFixture.corpusGit)
        } throws: { Self.isClonesRefusal($0) }
        #expect(!FileManager.default.fileExists(atPath: clones.path))
    }

    @Test("Under the https-only policy a local-path or ext:: submodule URL is reported missing, nothing cloned")
    func transportPolicy() throws {
        let local = try CorpusGitFixture()
        defer { local.remove() }
        let localCommit = try local.commitFile("L.swift", "let local = 1\n")
        let origin = try CorpusGitFixture()
        defer { origin.remove() }
        try origin.commitFile("README.md", "base\n")
        let marker = FileManager.default.temporaryDirectory
            .appendingPathComponent("td-review-corpus-ext-\(UUID().uuidString)").path
        try origin.git("config", "-f", ".gitmodules", "submodule.Local.path", "Vendor/Local")
        try origin.git("config", "-f", ".gitmodules", "submodule.Local.url", local.path)
        try origin.git("config", "-f", ".gitmodules", "submodule.Ext.path", "Vendor/Ext")
        try origin.git("config", "-f", ".gitmodules", "submodule.Ext.url", "ext::sh -c touch% \(marker)")
        try origin.git("add", ".gitmodules")
        try origin.git("update-index", "--add", "--cacheinfo", "160000,\(localCommit),Vendor/Local")
        try origin.git("update-index", "--add", "--cacheinfo", "160000,\(localCommit),Vendor/Ext")
        try origin.git("commit", "--quiet", "-m", "submodules")
        let commit = try origin.git("rev-parse", "HEAD")
        let clones = Self.temporaryDirectory("policy")
        defer { try? FileManager.default.removeItem(at: clones) }
        let root = clones.appendingPathComponent("1").path
        try CorpusGitFixture.corpusGit.clone(origin.path, to: root)

        let fetched = SubmoduleFetcher(git: CorpusGitFixture.productionGit).fetch(commits: [commit], in: root)
        #expect(fetched.unfetched.isEmpty)
        #expect(fetched.missing == ["Vendor/Ext@\(localCommit)", "Vendor/Local@\(localCommit)"])
        for path in ["Vendor/Local", "Vendor/Ext"] {
            let contents = (try? FileManager.default.contentsOfDirectory(atPath: root + "/" + path)) ?? []
            #expect(contents.isEmpty, "\(path)")
        }
        #expect(!FileManager.default.fileExists(atPath: marker))
    }

    @Test("A submodule path that runs through a symbolic link is reported missing, and no git runs behind it")
    func symlinkedSubmodulePath() throws {
        let upstream = try CorpusGitFixture()
        defer { upstream.remove() }
        try upstream.commitFile("U.txt", "u\n")
        try upstream.git("tag", "v9")
        let outer = try CorpusGitFixture()
        defer { outer.remove() }
        try outer.commitFile("O.txt", "o\n")
        try outer.git("remote", "add", "origin", upstream.path)
        let origin = try CorpusGitFixture()
        defer { origin.remove() }
        try origin.commitFile("README.md", "base\n")
        let gone = String(repeating: "6", count: 40)
        try origin.git("update-index", "--add", "--cacheinfo", "160000,\(gone),Vendor/X")
        try origin.git("commit", "--quiet", "-m", "gitlink")
        let linked = try origin.git("rev-parse", "HEAD")
        try origin.git("rm", "--quiet", "--cached", "Vendor/X")
        try FileManager.default.createDirectory(
            at: origin.root.appendingPathComponent("Vendor"), withIntermediateDirectories: true
        )
        try FileManager.default.createSymbolicLink(
            atPath: origin.root.appendingPathComponent("Vendor/X").path, withDestinationPath: "../../.."
        )
        try origin.commit("symlink")
        let root = outer.root.appendingPathComponent("clones/1").path
        try CorpusGitFixture.corpusGit.clone(origin.path, to: root)

        let fetched = SubmoduleFetcher(git: CorpusGitFixture.corpusGit).fetch(commits: [linked], in: root)
        #expect(fetched.unfetched.isEmpty)
        #expect(fetched.missing == ["Vendor/X@\(gone)"])
        #expect(try outer.git("tag", "--list").isEmpty)
        #expect(try outer.git("for-each-ref", "refs/remotes").isEmpty)
    }

    @Test("Only an absolute URL with an allowed scheme is fetchable; paths stay inside the root")
    func fetchableURLsAndPaths() throws {
        let https: Set<String> = ["https"]
        #expect(SubmoduleFetcher.isFetchable("https://github.com/o/r.git", schemes: https))
        #expect(SubmoduleFetcher.isFetchable("HTTPS://github.com/o/r.git", schemes: https))
        #expect(!SubmoduleFetcher.isFetchable("file:///tmp/r", schemes: https))
        #expect(SubmoduleFetcher.isFetchable("file:///tmp/r", schemes: ["https", "file"]))
        let refused = [
            "/Users/someone/private", ".", "sub/dir", "git@github.com:o/r.git", "ext::sh -c x", "hg::https://x",
        ]
        for url in refused {
            #expect(!SubmoduleFetcher.isFetchable(url, schemes: https), "\(url)")
        }
        let root = Self.temporaryDirectory("inside")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        #expect(SubmoduleFetcher.staysInside("Vendor/X", root: root.path))
        for path in ["../X", "Vendor/../../X", "/abs", "Vendor//X", "./X", ""] {
            #expect(!SubmoduleFetcher.staysInside(path, root: root.path), "\(path)")
        }
        try FileManager.default.createSymbolicLink(
            atPath: root.appendingPathComponent("Link").path, withDestinationPath: "/tmp"
        )
        #expect(!SubmoduleFetcher.staysInside("Link/X", root: root.path))
    }
}
