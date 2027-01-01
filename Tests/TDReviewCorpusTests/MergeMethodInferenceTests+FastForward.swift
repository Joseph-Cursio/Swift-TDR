import Foundation
@testable import TDReviewCorpus
import Testing

/// Fast-forward landings: the merge commit is the pull request's head (or in its history), so the
/// landed base is the default branch's commit before the push, never the first parent of a squash.
extension MergeMethodInferenceTests {
    @Test("A fast-forward of three commits (merge commit = head) lands on merge~3, never a squash of the last")
    func fastForward() throws {
        let fixture = try CorpusGitFixture()
        defer { fixture.remove() }
        let base = try fixture.commitFile("README.md", "base\n")
        try fixture.git("checkout", "--quiet", "-b", "feature")
        for index in 1...3 {
            try fixture.commitFile("Feature\(index).swift", "let value\(index) = \(index)\n")
        }
        try fixture.git("checkout", "--quiet", "main")
        try fixture.git("merge", "--quiet", "--ff-only", "feature")
        let merge = try fixture.git("rev-parse", "HEAD")
        try fixture.git("update-ref", CorpusGit.pullRef(16), merge)

        let pairs = try Self.infer(fixture, ScreenFixtures.drawn(16, merge: merge, head: merge, commits: 3))
        #expect(pairs.method == .fastForward)
        #expect(pairs.landedBase == base)
        #expect(pairs.landedHead == merge)
        #expect(pairs.reviewedHead == merge)
        #expect(pairs.reviewedBase == base)
        #expect(pairs.detail?.contains("the merge commit is the pull request's head") == true)

        try fixture.git("update-ref", "-d", CorpusGit.pullRef(16))
        let unfetched = try Self.infer(fixture, ScreenFixtures.drawn(16, merge: merge, head: merge, commits: 3))
        #expect(unfetched.method == .fastForward)
        #expect(unfetched.landedBase == base)
    }

    @Test("A fast-forwarded 'merge main into feature' head lands on its main-side parent")
    func fastForwardOfMergeHead() throws {
        let fixture = try CorpusGitFixture()
        defer { fixture.remove() }
        try fixture.commitFile("README.md", "base\n")
        try fixture.git("checkout", "--quiet", "-b", "feature")
        try fixture.commitFile("Feature1.swift", "let one = 1\n")
        try fixture.git("checkout", "--quiet", "main")
        let moved = try fixture.commitFile("Other.swift", "let other = 0\n")
        try fixture.git("checkout", "--quiet", "feature")
        try fixture.git("merge", "--quiet", "--no-ff", "-m", "Merge main into feature", "main")
        let head = try fixture.git("rev-parse", "HEAD")
        try fixture.git("checkout", "--quiet", "main")
        try fixture.git("merge", "--quiet", "--ff-only", "feature")
        try fixture.git("update-ref", CorpusGit.pullRef(17), head)

        let pairs = try Self.infer(fixture, ScreenFixtures.drawn(17, merge: head, head: head, commits: 2))
        #expect(pairs.method == .fastForward)
        #expect(pairs.landedBase == moved)
    }

    @Test("A fast-forward whose candidate bases diverge is unknown on the fork point, never a squash")
    func fastForwardAmbiguous() throws {
        let fixture = try CorpusGitFixture()
        defer { fixture.remove() }
        try fixture.commitFile("README.md", "base\n")
        try fixture.git("checkout", "--quiet", "-b", "other")
        let side = try fixture.commitFile("Side.swift", "let side = 0\n")
        try fixture.git("checkout", "--quiet", "main")
        try fixture.git("checkout", "--quiet", "-b", "feature")
        let feature = try fixture.commitFile("Feature1.swift", "let one = 1\n")
        try fixture.git("merge", "--quiet", "--no-ff", "-m", "Merge other into feature", "other")
        let head = try fixture.git("rev-parse", "HEAD")

        let pairs = try Self.infer(fixture, ScreenFixtures.drawn(18, merge: head, head: head, commits: 1))
        #expect(pairs.method == .unknown)
        #expect(pairs.landedBase == feature)
        #expect(pairs.landedBase != side)
        #expect(pairs.detail?.contains("the candidates diverge") == true)
    }
}
