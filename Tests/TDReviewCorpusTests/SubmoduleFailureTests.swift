import Foundation
import TDReviewCore
@testable import TDReviewCorpus
import Testing

@Suite("corpus fetch: a submodule commit is missing only when no remote has it (E13, E107)")
struct SubmoduleFailureTests {
    private static let goneMessage =
        "fatal: could not read Username for 'https://github.com': terminal prompts disabled\n"

    /// A repository with one commit, one that records it at `path`, and a clone of that one.
    private struct Setup {
        let sub: CorpusGitFixture
        let origin: CorpusGitFixture
        /// The submodule commit `origin` records.
        let recorded: String
        /// The commit of `origin` that records it.
        let commit: String
        let clones: URL

        /// The clone's directory, not made yet.
        var root: String { clones.appendingPathComponent("1").path }

        init(path: String = "Vendor/Sub") throws {
            sub = try CorpusGitFixture()
            recorded = try sub.commitFile("Sub.swift", "let sub = 1\n")
            origin = try CorpusGitFixture()
            try origin.git("submodule", "add", "--quiet", "file://" + sub.path, path)
            commit = try origin.commit("add the submodule")
            clones = FileManager.default.temporaryDirectory
                .appendingPathComponent("td-review-corpus-submodule-\(UUID().uuidString)", isDirectory: true)
        }

        func clone() throws {
            try CorpusGitFixture.corpusGit.clone(origin.path, to: root)
        }

        func fetch(_ git: CorpusGit, _ wanted: String? = nil) -> FetchedSubmodules {
            SubmoduleFetcher(git: git).fetch(commits: [wanted ?? commit], in: root)
        }

        func remove() {
            sub.remove()
            origin.remove()
            try? FileManager.default.removeItem(at: clones)
        }
    }

    /// Whether `arguments` would get a submodule from its remote, by `init` or by the fallback clone.
    private static func getsSubmodule(_ arguments: [String]) -> Bool {
        arguments.contains("submodule") || arguments.contains("clone")
    }

    @Test("A submodule whose connection drops is not fetched; one that is gone is missing")
    func failingSubmodule() throws {
        let setup = try Setup()
        defer { setup.remove() }
        try setup.clone()
        let dropping = FailingRemoteRunner { arguments, _ in
            Self.getsSubmodule(arguments) ? FailingRemoteRunner.dropped : nil
        }
        let dropped = setup.fetch(dropping.git)
        #expect(dropped.unfetched == ["Vendor/Sub@\(setup.recorded)"])
        #expect(dropped.missing.isEmpty)
        #expect(dropped.detail?.contains("RPC failed") == true)

        let gone = FailingRemoteRunner { arguments, _ in Self.getsSubmodule(arguments) ? Self.goneMessage : nil }
        #expect(setup.fetch(gone.git) == FetchedSubmodules(missing: ["Vendor/Sub@\(setup.recorded)"]))
        #expect(gone.pauses.isEmpty)
        #expect(setup.fetch(CorpusGitFixture.corpusGit) == FetchedSubmodules())
    }

    @Test("A submodule whose connection drops makes the whole fetch partial, and is named")
    func reported() throws {
        let setup = try Setup()
        defer { setup.remove() }
        try setup.origin.git("update-ref", "refs/pull/3/head", setup.commit)
        let corpus = try CorpusTemporaryDirectory()
        defer { corpus.remove() }
        let pullRequest = ScreenFixtures.drawn(
            3, merge: setup.commit, parents: [], head: setup.commit, databaseId: 5
        )
        try ScreenFixtures.record(ScreenFixtures.draw("d1", prs: [pullRequest]), in: corpus.store)
        let runner = FailingRemoteRunner { arguments, _ in
            arguments.last?.hasSuffix("Vendor/Sub") == true ? FailingRemoteRunner.dropped : nil
        }

        let report = try CorpusOperations.fetchDraw(
            "d1", clones: setup.clones, store: corpus.store, git: runner.git
        ) { _ in setup.origin.path }
        #expect(report.unfetchedPullRequests.map(\.unfetched) == [["Vendor/Sub@\(setup.recorded)"]])
        #expect(report.unfetchedPullRequests.first?.detail?.contains("RPC failed") == true)
        #expect(report.pullRequestsMissingObjects.isEmpty)
        #expect(report.exitStatus == .partial)
    }

    @Test("A submodule only the recorded commit names is cloned from its URL; a drop there is not an answer")
    func fallbackClone() throws {
        let setup = try Setup()
        defer { setup.remove() }
        try setup.origin.git("rm", "--quiet", "Vendor/Sub")
        try setup.origin.commit("remove the submodule")
        try setup.clone()
        let name = "Vendor/Sub@\(setup.recorded)"

        let dropping = FailingRemoteRunner { arguments, _ in
            arguments.contains("clone") ? FailingRemoteRunner.dropped : nil
        }
        #expect(setup.fetch(dropping.git).unfetched == [name])
        #expect(dropping.failures == CorpusGit.maximumAttempts)
        let gone = FailingRemoteRunner { arguments, _ in arguments.contains("clone") ? Self.goneMessage : nil }
        #expect(setup.fetch(gone.git) == FetchedSubmodules(missing: [name]))
        #expect(setup.fetch(CorpusGitFixture.corpusGit) == FetchedSubmodules())
    }

    @Test("The checkout's submodule URL gave no answer, so the recorded one being gone decides nothing", arguments: [
        FailingRemoteRunner.dropped, "fatal: The requested URL returned error: 403\n",
    ])
    func initWithoutAnswer(message: String) throws {
        let setup = try Setup()
        defer { setup.remove() }
        try setup.clone()
        let runner = FailingRemoteRunner { arguments, _ in
            arguments.contains("submodule") ? message : arguments.contains("clone") ? Self.goneMessage : nil
        }
        let fetched = setup.fetch(runner.git)
        #expect(fetched.unfetched == ["Vendor/Sub@\(setup.recorded)"])
        #expect(fetched.missing.isEmpty)
    }

    @Test("A nested submodule that drops is named under its parent's path")
    func nested() throws {
        let middle = try Setup(path: "Inner")
        defer { middle.remove() }
        let origin = try CorpusGitFixture()
        defer { origin.remove() }
        try origin.git("submodule", "add", "--quiet", "file://" + middle.origin.path, "Middle")
        let commit = try origin.commit("add the submodule")
        try CorpusGitFixture.corpusGit.clone(origin.path, to: middle.root)
        let runner = FailingRemoteRunner { arguments, _ in
            Self.getsSubmodule(arguments) && arguments.last?.hasSuffix("Inner") == true
                ? FailingRemoteRunner.dropped : nil
        }

        let fetched = middle.fetch(runner.git, commit)
        #expect(fetched.unfetched == ["Middle/Inner@\(middle.recorded)"])
        #expect(fetched.detail?.contains("RPC failed") == true)
        #expect(fetched.missing.isEmpty)
    }

    @Test("A submodule commit that is gone does not fail the fetch of the repository that records it")
    func recursionOff() throws {
        let setup = try Setup()
        defer { setup.remove() }
        try setup.clone()
        let git = CorpusGitFixture.corpusGit
        #expect(setup.fetch(git) == FetchedSubmodules())
        let absent = String(repeating: "4", count: 40)
        try setup.origin.git("update-index", "--cacheinfo", "160000,\(absent),Vendor/Sub")
        try setup.origin.git("commit", "--quiet", "-m", "bump the submodule")
        let bumped = try setup.origin.git("rev-parse", "HEAD")
        try setup.origin.git("update-ref", "refs/pull/4/head", bumped)

        #expect(git.fetchPullHead(4, in: setup.root) == .present)
        try git.fetchOrigin(in: setup.root)
        #expect(setup.fetch(git, bumped) == FetchedSubmodules(missing: ["Vendor/Sub@\(absent)"]))
    }
}
