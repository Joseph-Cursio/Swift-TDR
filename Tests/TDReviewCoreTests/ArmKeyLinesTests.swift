@testable import TDReviewCore
import Testing

/// IN-2 in the provenance block: each revision's partition hashes beside its SHA, each arm's key,
/// and the labels that say which partitions and keys are shared.
@Suite("IN-2: arm keys in the header and the JSON")
struct ArmKeyLinesTests {
    static let fingerprint = EnvironmentFingerprint(["os": "macOS 27.3", "toolchain": "Swift 6.4"])

    static func arms(head: PartitionHashes) -> [ArmResult] {
        Arm.allCases.map { arm in
            ArmResult(
                arm: arm, status: .ran, fingerprint: fingerprint,
                key: ArmKeyFixture.key(arm, fingerprint: fingerprint, head: head)
            )
        }
    }

    @Test("The base's and head's trees sit beside their SHAs; a head partition equal to the base's says so")
    func treesBesideCommits() {
        let changedTests = PartitionHashes(production: ArmKeyFixture.base.production, test: ArmKeyFixture.head.test)
        let arms = Self.arms(head: changedTests)
        let base = ArmKeyLines.trees(.base, arms: arms)
        let head = ArmKeyLines.trees(.head, arms: arms)
        let short = { (hash: String) in String(hash.prefix(12)) }
        #expect(base == [
            "    trees (IN-2): production \(short(ArmKeyFixture.base.production)), "
                + "tests \(short(ArmKeyFixture.base.test))",
        ])
        #expect(head == [
            "    trees (IN-2): production \(short(ArmKeyFixture.base.production)) (same as base), "
                + "tests \(short(ArmKeyFixture.head.test))",
        ])
        #expect(ArmKeyLines.trees(.head, arms: arms, outside: true).first?.contains(
            "(same as base in this package), tests"
        ) == true)
    }

    @Test("CM-18: an arm whose key equals an earlier arm's names it; arms without keys print nothing")
    func sharedKeys() throws {
        let unchangedTests = PartitionHashes(production: ArmKeyFixture.head.production, test: ArmKeyFixture.base.test)
        let arms = Self.arms(head: unchangedTests)
        let r01 = try #require(arms.first { $0.arm == .r01 })
        let r00Key = try #require(arms.first?.key?.key)
        #expect(ArmKeyLines.key(of: r01, among: arms) == [
            "    key (IN-2): \(r00Key.prefix(12)) (same as R00: same trees, fingerprint and tool)",
        ])
        #expect(ArmKeyLines.key(of: r01, among: arms, outside: true) == [
            "    key (IN-2): \(r00Key.prefix(12)) (same as R00: same trees in this package, fingerprint and tool)",
        ])
        let keyless = ArmResult(arm: .r00, status: .ran)
        #expect(ArmKeyLines.key(of: keyless, among: [keyless]).isEmpty)
        #expect(ArmKeyLines.trees(.base, arms: [keyless]).isEmpty)
    }

    @Test("The terminal prints the trees and keys; the JSON carries every arm's key and partitions whole")
    func reported() throws {
        let report = try LedgerGoldenTests.report()
        let text = MatrixRenderer.text(report, all: false, fullProvenance: true)
        #expect(text.contains("\n    trees (IN-2): production \(ArmKeyFixture.base.production.prefix(12)), "))
        #expect(text.contains("\n    key (IN-2): "))
        let document = try PRReportDocumentTests.json(try MatrixRenderer.json(report))
        let header = try #require(document["header"] as? [String: Any])
        let arms = try #require(header["arms"] as? [[String: Any]])
        #expect(arms.count == 4)
        for (entry, arm) in zip(arms, report.arms) {
            #expect(entry["key"] as? String == arm.key?.key)
            #expect(entry["production_key"] as? String == arm.key?.production)
            #expect(entry["test_key"] as? String == arm.key?.test)
            #expect((entry["key"] as? String)?.count == 64)
        }
    }
}
