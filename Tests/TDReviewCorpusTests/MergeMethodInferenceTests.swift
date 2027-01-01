import Foundation
@testable import TDReviewCorpus
import Testing

@Suite("Merge method and landed pair from the merge commit")
struct MergeMethodInferenceTests {
    /// A repository with a base commit on `main`, a `feature` branch off it and `main` moved on.
    private struct Branched {
        let fixture: CorpusGitFixture
        let base: String
        let moved: String
        let feature: String
    }

    /// A repository whose `main` has a base commit, and a `feature` branch of `count` commits off it;
    /// `main` then moves on by one commit.
    private static func branched(count: Int) throws -> Branched {
        let fixture = try CorpusGitFixture()
        let base = try fixture.commitFile("README.md", "base\n")
        try fixture.git("checkout", "--quiet", "-b", "feature")
        var feature = base
        for index in 1...count {
            feature = try fixture.commitFile("Feature\(index).swift", "let value\(index) = \(index)\n")
        }
        try fixture.git("checkout", "--quiet", "main")
        let moved = try fixture.commitFile("Other.swift", "let other = 0\n")
        return Branched(fixture: fixture, base: base, moved: moved, feature: feature)
    }

    static func infer(
        _ fixture: CorpusGitFixture, _ pullRequest: DrawnPullRequest
    ) throws -> InferredPairs {
        try MergeMethodInference(git: CorpusGitFixture.corpusGit, root: fixture.path).infer(pullRequest)
    }

    @Test("A merge commit with two parents is a merge; the reviewed pair comes from the pull ref")
    func merge() throws {
        let branched = try Self.branched(count: 2)
        let fixture = branched.fixture
        let base = branched.base
        let moved = branched.moved
        let feature = branched.feature
        defer { fixture.remove() }
        try fixture.git("merge", "--quiet", "--no-ff", "-m", "Merge feature", "feature")
        let merge = try fixture.git("rev-parse", "HEAD")
        try fixture.git("update-ref", CorpusGit.pullRef(7), feature)

        let pairs = try Self.infer(fixture, ScreenFixtures.drawn(7, merge: merge, head: feature, commits: 2))
        #expect(pairs.method == .merge)
        #expect(pairs.landedBase == moved)
        #expect(pairs.landedHead == merge)
        #expect(pairs.reviewedHead == feature)
        #expect(pairs.reviewedBase == base)
        #expect(pairs.detail == nil)
    }

    @Test("A squash of three commits lands on the first parent")
    func squash() throws {
        let branched = try Self.branched(count: 3)
        let fixture = branched.fixture
        let base = branched.base
        let moved = branched.moved
        let feature = branched.feature
        defer { fixture.remove() }
        try fixture.git("merge", "--quiet", "--squash", "feature")
        let merge = try fixture.commit("Squashed feature (#8)")
        try fixture.git("update-ref", CorpusGit.pullRef(8), feature)

        let pairs = try Self.infer(fixture, ScreenFixtures.drawn(8, merge: merge, head: feature, commits: 3))
        #expect(pairs.method == .squash)
        #expect(pairs.landedBase == moved)
        #expect(pairs.reviewedBase == base)
    }

    @Test("A rebase of three commits lands on merge~3, verified by patch ID")
    func rebase() throws {
        let branched = try Self.branched(count: 3)
        let fixture = branched.fixture
        let base = branched.base
        let moved = branched.moved
        let feature = branched.feature
        defer { fixture.remove() }
        try fixture.git("cherry-pick", "\(base)..\(feature)")
        let merge = try fixture.git("rev-parse", "HEAD")
        try fixture.git("update-ref", CorpusGit.pullRef(9), feature)

        let pairs = try Self.infer(fixture, ScreenFixtures.drawn(9, merge: merge, head: feature, commits: 3))
        #expect(pairs.method == .rebase)
        #expect(pairs.landedBase == moved)
        #expect(pairs.landedHead == merge)
        #expect(pairs.reviewedHead == feature)
        #expect(pairs.reviewedBase == base)
    }

    @Test("Without the pull ref, several commits on one parent are unknown and land on the first parent")
    func unknownWithoutPullRef() throws {
        let branched = try Self.branched(count: 3)
        let fixture = branched.fixture
        let base = branched.base
        let feature = branched.feature
        defer { fixture.remove() }
        try fixture.git("cherry-pick", "\(base)..\(feature)")
        let merge = try fixture.git("rev-parse", "HEAD")
        let firstParent = try fixture.git("rev-parse", "HEAD^")

        let pairs = try Self.infer(fixture, ScreenFixtures.drawn(10, merge: merge, head: feature, commits: 3))
        #expect(pairs.method == .unknown)
        #expect(pairs.landedBase == firstParent)
        #expect(pairs.reviewedHead == nil)
        #expect(pairs.reviewedBase == nil)
        #expect(pairs.detail?.contains("no fetched pull ref") == true)
    }

    @Test("A rebase whose context lines moved keeps author, time and subject: rebase, patch IDs only noted")
    func rebaseWithChangedContext() throws {
        let fixture = try CorpusGitFixture()
        defer { fixture.remove() }
        let lines = (1...6).map { "l\($0)\n" }
        let base = try fixture.commitFile("L.txt", lines.joined())
        try fixture.git("checkout", "--quiet", "-b", "feature")
        var edited = lines
        edited[3] = "l4 changed\n"
        try fixture.write("L.txt", edited.joined())
        try fixture.commit("Change line four")
        let feature = try fixture.commitFile("Feature.swift", "let feature = 1\n")
        try fixture.git("checkout", "--quiet", "main")
        var upstream = lines
        upstream[1] = "l2 upstream\n"
        try fixture.write("L.txt", upstream.joined())
        let moved = try fixture.commit("Upstream edit two lines above")
        try fixture.git("cherry-pick", "\(base)..\(feature)")
        let merge = try fixture.git("rev-parse", "HEAD")
        try fixture.git("update-ref", CorpusGit.pullRef(11), feature)

        let pairs = try Self.infer(fixture, ScreenFixtures.drawn(11, merge: merge, head: feature, commits: 2))
        #expect(pairs.method == .rebase)
        #expect(pairs.landedBase == moved)
        #expect(pairs.detail?.contains("1 of 2 rebased commits have another patch ID") == true)
    }

    @Test("A pull request branch holding a merge commit rebases its own commits only: merge~2, not merge~3")
    func rebaseOfBranchWithMergeCommit() throws {
        let fixture = try CorpusGitFixture()
        defer { fixture.remove() }
        let base = try fixture.commitFile("README.md", "base\n")
        try fixture.git("checkout", "--quiet", "-b", "feature")
        try fixture.commitFile("Feature1.swift", "let one = 1\n")
        try fixture.git("checkout", "--quiet", "main")
        let moved = try fixture.commitFile("Other.swift", "let other = 0\n")
        try fixture.git("checkout", "--quiet", "feature")
        try fixture.git("merge", "--quiet", "--no-ff", "-m", "Merge main into feature", "main")
        let feature = try fixture.commitFile("Feature2.swift", "let two = 2\n")
        try fixture.git("checkout", "--quiet", "main")
        let own = try fixture.git("rev-list", "--reverse", "--no-merges", "\(moved)..\(feature)")
            .split(separator: "\n")
            .map(String.init)
        for commit in own {
            try fixture.git("cherry-pick", commit)
        }
        let merge = try fixture.git("rev-parse", "HEAD")
        try fixture.git("update-ref", CorpusGit.pullRef(14), feature)

        let pairs = try Self.infer(fixture, ScreenFixtures.drawn(14, merge: merge, head: feature, commits: 3))
        #expect(own.count == 2)
        #expect(pairs.method == .rebase)
        #expect(pairs.landedBase == moved)
        #expect(pairs.landedBase != base)

        let firstParent = try fixture.git("rev-parse", "HEAD^")
        let pullRequest = ScreenFixtures.drawn(14, merge: merge, parents: [firstParent], head: feature, commits: 3)
        let landed = CorpusOperations.landedCommits(pullRequest, git: CorpusGitFixture.corpusGit, root: fixture.path)
        #expect(landed.contains(moved), "fetch initialises the gitlinks of the landed base merge~2")
        #expect(landed.first == merge)
        #expect(Set(landed).count == landed.count)
    }

    @Test("Landed commits matching the pull request's only in part are unknown, landing on the first parent")
    func partialMatch() throws {
        let branched = try Self.branched(count: 2)
        let fixture = branched.fixture
        let base = branched.base
        let feature = branched.feature
        defer { fixture.remove() }
        try fixture.write("Feature1.swift", "let value1 = 10\n")
        let firstParent = try fixture.commit("Combined first change")
        try fixture.git("cherry-pick", feature)
        let merge = try fixture.git("rev-parse", "HEAD")
        try fixture.git("update-ref", CorpusGit.pullRef(15), feature)

        let pairs = try Self.infer(fixture, ScreenFixtures.drawn(15, merge: merge, head: feature, commits: 2))
        #expect(pairs.method == .unknown)
        #expect(pairs.landedBase == firstParent)
        #expect(pairs.reviewedBase == base)
        #expect(pairs.detail?.contains("do not match them in order") == true)
    }

    @Test("A one-commit pull request reads as a squash on the first parent")
    func oneCommit() throws {
        let branched = try Self.branched(count: 1)
        let fixture = branched.fixture
        let moved = branched.moved
        let feature = branched.feature
        defer { fixture.remove() }
        try fixture.git("cherry-pick", feature)
        let merge = try fixture.git("rev-parse", "HEAD")

        let pairs = try Self.infer(fixture, ScreenFixtures.drawn(12, merge: merge, head: feature))
        #expect(pairs.method == .squash)
        #expect(pairs.landedBase == moved)
    }

    @Test("A merge commit the clone lacks is a missing input")
    func missingMergeCommit() throws {
        let fixture = try CorpusGitFixture()
        defer { fixture.remove() }
        try fixture.commitFile("README.md", "base\n")
        let absent = String(repeating: "1", count: 40)
        #expect(throws: CorpusError.missingInput("the merge commit \(absent) is not in the clone")) {
            try Self.infer(fixture, ScreenFixtures.drawn(13, merge: absent))
        }
    }
}
