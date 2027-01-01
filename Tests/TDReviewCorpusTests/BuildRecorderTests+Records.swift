import Foundation
@testable import TDReviewCorpus
import Testing

/// The build record's guards: one TD-Review binary per draw, and an opened evaluation draw's record never
/// missing or rolled back.
extension BuildRecorderTests {
    @Test("A later batch under another TD-Review binary with the same --version is refused; build.json names it")
    func binaryMismatch() throws {
        let fixture = try BuildDrawFixture(split: .tuning)
        defer { fixture.remove() }
        let first = BuildDrawFixture.tdReview(Self.builds)
        let document = try fixture.recorder(tdReview: first).build(BuildRequest(name: "d1", only: ["owner/repo#1"]))
        let digest = try TDReviewRunner(binary: fixture.binary).binaryDigest()
        #expect(document.revidBinarySha256 == digest)
        #expect(digest.count == 64)

        try Data("TD-Review binary 2\n".utf8).write(to: URL(fileURLWithPath: fixture.binary))
        let second = BuildDrawFixture.tdReview(Self.builds)
        #expect {
            try fixture.recorder(tdReview: second).build(BuildRequest(name: "d1"))
        } throws: { error in
            guard case CorpusError.refusal(let message) = error else {
                return false
            }
            return message.contains("TD-Review binary of SHA-256 \(digest.prefix(12))")
        }
        #expect(second.invocations.allSatisfy { !$0.contains("pr") })
        #expect(try fixture.build()?.prs.map(\.status) == [.builds, .notRun, .notRun])
    }

    @Test("§13.3: an opened evaluation draw whose build.json is gone or rolled back is refused before TD-Review runs")
    func evaluationRecordTampering() throws {
        let fixture = try BuildDrawFixture(split: .evaluation)
        defer { fixture.remove() }
        try fixture.repository.commit("draw d1")
        let first = BuildDrawFixture.tdReview(Self.builds, Self.headBroken)
        try fixture.recorder(tdReview: first).build(BuildRequest(name: "d1", open: true))
        #expect(try fixture.store.readLedger().draws[0].openedRevidBinary
            == (try TDReviewRunner(binary: fixture.binary).binaryDigest()))
        let record = fixture.store.drawFile("d1", "build.json")
        let saved = try fixture.store.read(record)

        try FileManager.default.removeItem(at: record)
        let missing = BuildDrawFixture.tdReview(Self.builds, Self.builds)
        #expect {
            try fixture.recorder(tdReview: missing).build(BuildRequest(name: "d1", open: true))
        } throws: { error in
            guard case CorpusError.refusal(let message) = error else {
                return false
            }
            return message.contains("build.json is missing")
        }
        #expect(missing.invocations.isEmpty)

        var rolledBack = try CorpusCoding.decode(BuildDocument.self, from: saved)
        rolledBack.prs[0] = BuildEntry(id: rolledBack.prs[0].id, status: .notRun)
        try fixture.store.writeBuild(rolledBack)
        let reverted = BuildDrawFixture.tdReview(Self.builds)
        #expect {
            try fixture.recorder(tdReview: reverted).build(BuildRequest(name: "d1", open: true))
        } throws: { error in
            guard case CorpusError.refusal(let message) = error else {
                return false
            }
            return message.contains("owner/repo#1")
        }
        #expect(reverted.invocations.isEmpty)

        try fixture.store.write(saved, to: record)
        try fixture.repository.commit("build results")
        try FileManager.default.removeItem(at: record)
        let deleted = BuildDrawFixture.tdReview()
        #expect(throws: CorpusError.self) {
            try fixture.recorder(tdReview: deleted).build(BuildRequest(name: "d1", open: true))
        }
        #expect(deleted.invocations.isEmpty)
    }
}
