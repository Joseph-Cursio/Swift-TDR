import Foundation
@testable import TDReviewCorpus
import Testing

/// What the screen reads when the clone lacks something (E107).
extension PRScreenerTests {
    @Test("A merge commit the remote does not have is missing-commit; one nobody got an answer for is not-fetched")
    func missingCommit() throws {
        let clones = try Clones()
        defer { clones.remove() }
        try clones.fixture.commitFile("README.md", "one\n")
        let absent = String(repeating: "2", count: 40)

        let unasked = clones.screener.screen(ScreenFixtures.drawn(5, merge: absent))
        #expect(unasked.status == .notFetched)
        #expect(unasked.detail == "the merge commit \(absent) is not in the clone, and no corpus fetch got the answer "
            + "that the remote does not have it (run corpus fetch)")

        let entry = try clones.screen(ScreenFixtures.drawn(5, merge: absent))
        #expect(entry.status == .missingCommit)
        #expect(entry.detail == "the merge commit \(absent) is not in the clone")
        #expect(entry.mergeMethod == nil)

        let elsewhere = clones.screener.screen(ScreenFixtures.drawn(6, merge: absent, databaseId: 1))
        #expect(elsewhere.status == .notFetched)
        #expect(elsewhere.detail == "no clone of the repository (run corpus fetch)")
    }

    @Test("A clone with no fetch note screens when it has the merge commit and the pull ref, and only then")
    func noFetchNote() throws {
        let clones = try Clones()
        defer { clones.remove() }
        let (_, merge) = try Self.package(clones)
        let pullRequest = ScreenFixtures.drawn(1, merge: merge)

        let without = clones.screener.screen(pullRequest)
        #expect(without.status == .notFetched)
        #expect(without.detail?.hasPrefix("refs/pull/1/head is not in the clone") == true)
        #expect(without.landedBase == nil)
        try clones.fixture.git("update-ref", CorpusGit.pullRef(1), merge)
        #expect(clones.screener.screen(pullRequest).status == .screened)
    }

    @Test("A clone git refuses to read is an error, and a note without the commit never makes it missing")
    func unreadableClone() throws {
        let clones = try Clones()
        defer { clones.remove() }
        let (_, merge) = try Self.package(clones)
        let pullRequest = ScreenFixtures.drawn(1, merge: merge)
        try FetchRecord(root: clones.fixture.root.path).write(absent: [], pullRequest: 1)
        let refusing = CorpusGit(
            extraConfiguration: [], extraEnvironment: ["GIT_TEST_ASSUME_DIFFERENT_OWNER": "1"]
        )

        let entry = PRScreener(clones: clones.directory, git: refusing).screen(pullRequest)
        #expect(entry.status == .error)
        #expect(entry.detail?.contains("dubious ownership") == true)
        let gone = ScreenFixtures.drawn(1, merge: String(repeating: "2", count: 40))
        #expect(clones.screener.screen(gone).status == .notFetched)
    }
}
