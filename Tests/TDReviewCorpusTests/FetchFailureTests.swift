import Foundation
import TDReviewCore
@testable import TDReviewCorpus
import Testing

@Suite("corpus fetch: a failed connection is tried again, and never reads as a commit the remote lacks (E107)")
struct FetchFailureTests {
    /// One origin, a corpus whose draw `d1` draws from it, and a clones directory.
    private struct Setup {
        let origin: CorpusGitFixture
        let corpus: CorpusTemporaryDirectory
        let clones: URL
        /// A squash-merged pull request whose ref and commits the origin has.
        let landed: DrawnPullRequest

        init() throws {
            origin = try CorpusGitFixture()
            corpus = try CorpusTemporaryDirectory()
            clones = FileManager.default.temporaryDirectory
                .appendingPathComponent("td-review-corpus-failures-\(UUID().uuidString)", isDirectory: true)
            try origin.write("Package.swift", ScreenFixtures.manifest)
            try origin.write("Sources/Lib/Lib.swift", ScreenFixtures.library)
            try origin.write("Tests/LibTests/MathTests.swift", ScreenFixtures.baseTests)
            let base = try origin.commit("base")
            let merge = try origin.commitFile("Tests/LibTests/MathTests.swift", ScreenFixtures.headTests)
            try origin.git("update-ref", "refs/pull/1/head", merge)
            landed = ScreenFixtures.drawn(1, merge: merge, parents: [base], head: merge, databaseId: 77)
        }

        /// Pull request `number`, whose merge commit is in no repository.
        func unknown(_ number: Int, databaseId: Int = 77) -> DrawnPullRequest {
            let commit = String(repeating: "7", count: 40)
            return ScreenFixtures.drawn(number, merge: commit, parents: [], head: commit, databaseId: databaseId)
        }

        func draw(_ pullRequests: [DrawnPullRequest]) throws {
            try ScreenFixtures.record(ScreenFixtures.draw("d1", prs: pullRequests), in: corpus.store)
        }

        func fetch(_ git: CorpusGit) throws -> FetchReport {
            try CorpusOperations.fetchDraw("d1", clones: clones, store: corpus.store, git: git) { _ in origin.path }
        }

        func statuses() throws -> [ScreenStatus] {
            let screen = try CorpusOperations.screenDraw(
                "d1", clones: clones, store: corpus.store, identity: CorpusFixtures.identity,
                git: CorpusGitFixture.corpusGit
            )
            return screen.prs.map(\.status)
        }

        func remove() {
            origin.remove()
            corpus.remove()
            try? FileManager.default.removeItem(at: clones)
        }
    }

    @Test("A clone that keeps failing is reported apart from missing commits; the others are still fetched")
    func failingClone() throws {
        let setup = try Setup()
        defer { setup.remove() }
        try setup.draw([setup.unknown(5, databaseId: 12), setup.landed, setup.unknown(2)])
        let runner = FailingRemoteRunner { arguments, _ in
            arguments.contains("clone") && arguments.last?.hasSuffix("/12") == true
                ? FailingRemoteRunner.dropped : nil
        }

        let report = try setup.fetch(runner.git)
        #expect(Set(report.repositories.map(\.action)) == [.failed, .cloned])
        #expect(report.unfetchedRepositories.map(\.databaseId) == [12])
        #expect(report.unfetchedRepositories.first?.detail?.contains("RPC failed") == true)
        #expect(report.pullRequestsMissingObjects.map(\.id) == [setup.unknown(2).id])
        #expect(report.exitStatus == .partial)
        #expect(runner.failures == CorpusGit.maximumAttempts)
        #expect(runner.pauses == [2, 4, 8])
        #expect(try setup.statuses() == [.notFetched, .screened, .missingCommit])

        let again = try setup.fetch(CorpusGitFixture.corpusGit)
        #expect(again.exitStatus == .completed)
        #expect(try setup.statuses() == [.missingCommit, .screened, .missingCommit])
    }

    @Test("A clone that fails twice and then works is a clone")
    func cloneRetried() throws {
        let setup = try Setup()
        defer { setup.remove() }
        try setup.draw([setup.landed])
        let runner = FailingRemoteRunner { arguments, failures in
            arguments.contains("clone") && failures < 2 ? FailingRemoteRunner.dropped : nil
        }

        let report = try setup.fetch(runner.git)
        #expect(report.repositories.map(\.action) == [.cloned])
        #expect(report.exitStatus == .completed)
        #expect(runner.pauses == [2, 4])
    }

    @Test("A repository that is gone is not tried again")
    func goneRepository() throws {
        let setup = try Setup()
        defer { setup.remove() }
        try setup.draw([setup.landed])
        let runner = FailingRemoteRunner { _, _ in nil }
        let report = try CorpusOperations.fetchDraw(
            "d1", clones: setup.clones, store: setup.corpus.store, git: runner.git
        ) { _ in "/nonexistent/td-review-corpus-gone" }
        #expect(report.repositories.map(\.action) == [.failed])
        #expect(report.exitStatus == .partial)
        #expect(runner.pauses.isEmpty)
    }

    @Test("A connection that drops on a commit or the pull ref leaves the pull request not-fetched")
    func failingObjects() throws {
        let setup = try Setup()
        defer { setup.remove() }
        let unknown = setup.unknown(2)
        try setup.draw([setup.landed, unknown])
        let commit = FailingRemoteRunner { arguments, _ in
            arguments.last == unknown.mergeCommit ? FailingRemoteRunner.dropped : nil
        }

        let report = try setup.fetch(commit.git)
        let pullRequest = try #require(report.unfetchedPullRequests.first)
        #expect(report.unfetchedPullRequests.count == 1)
        #expect(pullRequest.unfetched == [unknown.mergeCommit])
        #expect(pullRequest.detail == "error: RPC failed; curl 56 Recv failure: Connection reset by peer")
        #expect(report.pullRequestsMissingObjects.isEmpty)
        #expect(report.unfetchedRepositories.isEmpty)
        #expect(report.exitStatus == .partial)
        #expect(try setup.statuses() == [.screened, .notFetched])

        #expect(try setup.fetch(CorpusGitFixture.corpusGit).exitStatus == .completed)
        #expect(try setup.statuses() == [.screened, .missingCommit])

        try FileManager.default.removeItem(at: setup.clones)
        let ref = FailingRemoteRunner { arguments, _ in
            arguments.last?.hasPrefix("+refs/pull/1/") == true ? FailingRemoteRunner.dropped : nil
        }
        let second = try setup.fetch(ref.git)
        #expect(second.unfetchedPullRequests.map(\.unfetched) == [["refs/pull/1/head"]])
        #expect(try setup.statuses() == [.notFetched, .missingCommit])
    }

    @Test("A failed update of an existing clone does not undo what it has")
    func failingUpdate() throws {
        let setup = try Setup()
        defer { setup.remove() }
        try setup.draw([setup.landed])
        #expect(try setup.fetch(CorpusGitFixture.corpusGit).exitStatus == .completed)
        try FileManager.default.removeItem(at: setup.corpus.url)
        try setup.draw([setup.landed, setup.unknown(2)])
        let runner = FailingRemoteRunner { arguments, _ in
            arguments.contains("fetch") ? "fatal: unable to access 'https://x/': Could not resolve host: x\n" : nil
        }

        let report = try setup.fetch(runner.git)
        #expect(report.repositories.map(\.action) == [.failed])
        #expect(report.exitStatus == .partial)
        #expect(try setup.statuses() == [.screened, .notFetched])
    }

    @Test("A message git is not known to give is no answer either, and is not tried again")
    func unknownMessage() throws {
        let setup = try Setup()
        defer { setup.remove() }
        let unknown = setup.unknown(2)
        try setup.draw([setup.landed, unknown])
        let runner = FailingRemoteRunner { arguments, _ in
            arguments.last == unknown.mergeCommit || arguments.last?.hasPrefix("+refs/pull/1/") == true
                ? "fatal: unable to access 'https://x/': The requested URL returned error: 403\n" : nil
        }

        let report = try setup.fetch(runner.git)
        #expect(report.unfetchedPullRequests.map(\.unfetched) == [["refs/pull/1/head"], [unknown.mergeCommit]])
        #expect(report.pullRequestsMissingObjects.isEmpty)
        #expect(report.exitStatus == .partial)
        #expect(runner.pauses.isEmpty)
        #expect(try setup.statuses() == [.notFetched, .notFetched])
    }

    @Test("An existing clone whose branches cannot all be updated still gets its pull requests by name")
    func conflictingBranches() throws {
        let setup = try Setup()
        defer { setup.remove() }
        try setup.origin.git("branch", "topic")
        try setup.draw([setup.landed])
        #expect(try setup.fetch(CorpusGitFixture.corpusGit).exitStatus == .completed)
        try setup.origin.git("branch", "-D", "topic")
        try setup.origin.git("checkout", "--quiet", "-b", "topic/next")
        let base = try setup.origin.git("rev-parse", "HEAD")
        let merge = try setup.origin.commitFile("Sources/Lib/Lib.swift", ScreenFixtures.library + "\n// next\n")
        try setup.origin.git("update-ref", "refs/pull/3/head", merge)
        try FileManager.default.removeItem(at: setup.corpus.url)
        try setup.draw([ScreenFixtures.drawn(3, merge: merge, parents: [base], head: merge, databaseId: 77)])

        let report = try setup.fetch(CorpusGitFixture.corpusGit)
        #expect(report.repositories.map(\.action) == [.fetched])
        #expect(report.repositories.first?.detail?.hasPrefix("not every branch was updated: ") == true)
        #expect(report.exitStatus == .completed)
        #expect(try setup.statuses() == [.screened])
    }

    @Test("A server that refuses a commit by name has not answered until every branch was fetched")
    func refusedByName() throws {
        let setup = try Setup()
        defer { setup.remove() }
        let root = setup.clones.appendingPathComponent("1").path
        try CorpusGitFixture.corpusGit.clone(setup.origin.path, to: root)
        let commit = setup.unknown(2).mergeCommit
        let refusal = "error: Server does not allow request for unadvertised object \(commit)\n"
        let dropping = FailingRemoteRunner { arguments, _ in
            arguments.last == commit ? refusal : arguments.contains("--tags") ? FailingRemoteRunner.dropped : nil
        }
        #expect(dropping.git.fetchCommit(commit, in: root)
            == .unreached("error: RPC failed; curl 56 Recv failure: Connection reset by peer"))
        let answering = FailingRemoteRunner { arguments, _ in arguments.last == commit ? refusal : nil }
        #expect(answering.git.fetchCommit(commit, in: root) == .absent)
    }

    @Test("git's messages: an answer about the object or the repository, a failed connection, the rest", arguments: [
        ("fatal: remote error: upload-pack: not our ref 3333", RemoteFailure.objectAbsent),
        ("fatal: couldn't find remote ref refs/pull/99999999/head", .objectAbsent),
        ("error: Server does not allow request for unadvertised object 3333", .refusedByName),
        ("error: pathspec 'Vendor/X' did not match any file(s) known to git", .notRecorded),
        ("fatal: could not read Username for 'https://github.com': terminal prompts disabled", .repositoryAbsent),
        ("fatal: repository 'https://github.com/o/r.git/' not found", .repositoryAbsent),
        ("fatal: repository '/tmp/x' does not exist", .repositoryAbsent),
        ("fatal: transport 'file' not allowed", .repositoryAbsent),
        (FailingRemoteRunner.dropped, .transient),
        ("fatal: unable to access 'https://h/': Could not resolve host: h", .transient),
        ("fatal: unable to access 'https://h/': Failed to connect to h port 443 after 0 ms", .transient),
        ("fatal: unable to access 'https://h/': The requested URL returned error: 503", .transient),
        ("fatal: unable to access 'https://h/': The requested URL returned error: 403", .other),
        ("fatal: write error: No space left on device", .other),
        ("", .other),
    ])
    func messages(stderr: String, failure: RemoteFailure) {
        #expect(RemoteFailure(stderr: stderr) == failure)
    }
}
