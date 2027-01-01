import Foundation
import TDReviewCore
@testable import TDReviewSwiftProfile
import Testing

/// EX-10, SW-9: which tag a pin moves to under the resolution cutoff, and the header lines.
@Suite("Resolution cutoff tag selection (EX-10, SW-9)")
struct CutoffResolutionTests {
    private static func date(_ text: String) -> Int {
        let formatter = ISO8601DateFormatter()
        return Int(formatter.date(from: text)?.timeIntervalSince1970 ?? 0)
    }

    private static func tag(_ name: String, _ date: String) -> DependencyTag {
        DependencyTag(name: name, date: Self.date(date), revision: "rev-\(name)")
    }

    private static let march14 = ResolutionCutoff("2025-03-14")

    private static let sample = [
        tag("1.0.0", "2025-01-01T12:00:00Z"),
        tag("1.1.0", "2025-06-01T12:00:00Z"),
        tag("2.0.0", "2025-02-01T12:00:00Z"),
        tag("nightly", "2025-03-01T12:00:00Z"),
        tag("1.0.5-beta.1", "2025-03-01T12:00:00Z"),
    ]

    @Test("The newest tag by the cutoff and not above the ceiling wins; later, higher and non-version tags do not")
    func picksNewestEligible() throws {
        let cutoff = try #require(Self.march14)
        let picked = CutoffResolution.pick(tags: Self.sample, ceiling: SemanticVersion(tag: "1.1.0"), cutoff: cutoff)
        #expect(picked?.version.description == "1.0.0")
        #expect(picked?.tag.revision == "rev-1.0.0")
    }

    @Test("Without a ceiling the newest version dated by the cutoff wins")
    func noCeiling() throws {
        let cutoff = try #require(Self.march14)
        #expect(CutoffResolution.pick(tags: Self.sample, ceiling: nil, cutoff: cutoff)?.version.description == "2.0.0")
    }

    @Test("A tag on the cutoff day counts, up to its last second UTC; one second later does not")
    func cutoffDayIncluded() throws {
        let cutoff = try #require(Self.march14)
        let onTheDay = [Self.tag("1.0.0", "2025-01-01T00:00:00Z"), Self.tag("1.2.0", "2025-03-14T23:59:59Z")]
        #expect(CutoffResolution.pick(tags: onTheDay, ceiling: nil, cutoff: cutoff)?.version.description == "1.2.0")
        let late = [Self.tag("1.0.0", "2025-01-01T00:00:00Z"), Self.tag("1.2.0", "2025-03-15T00:00:00Z")]
        #expect(CutoffResolution.pick(tags: late, ceiling: nil, cutoff: cutoff)?.version.description == "1.0.0")
    }

    @Test("Nothing eligible gives nil: every tag is late, or excluded")
    func nothingEligible() throws {
        let cutoff = try #require(Self.march14)
        let late = [Self.tag("1.1.0", "2025-06-01T12:00:00Z")]
        #expect(CutoffResolution.pick(tags: late, ceiling: nil, cutoff: cutoff) == nil)
        let excluded = [Self.tag("1.0.0", "2025-01-01T12:00:00Z")]
        let rejected: Set = [try #require(SemanticVersion(tag: "1.0.0"))]
        #expect(CutoffResolution.pick(tags: excluded, ceiling: nil, cutoff: cutoff, excluding: rejected) == nil)
    }

    @Test("A v-prefixed tag is a version; the pick names it without the prefix")
    func vPrefix() throws {
        let cutoff = try #require(Self.march14)
        let tagged = [Self.tag("v1.3.0", "2025-01-01T12:00:00Z")]
        let picked = CutoffResolution.pick(tags: tagged, ceiling: nil, cutoff: cutoff)
        #expect(picked?.version.description == "1.3.0")
        #expect(picked?.tag.name == "v1.3.0")
    }

    @Test("Versions order by SemVer: a pre-release sits below its release", arguments: [
        ("1.0.0", "1.0.1"), ("1.9.0", "1.10.0"), ("1.0.0-alpha", "1.0.0"), ("1.0.0-alpha.2", "1.0.0-alpha.10"),
        ("1.0.0-1", "1.0.0-alpha"),
    ])
    func ordering(lower: String, higher: String) throws {
        #expect(try #require(SemanticVersion(tag: lower)) < (try #require(SemanticVersion(tag: higher))))
    }

    @Test("Tags that are not versions do not parse", arguments: ["nightly", "1.0", "1.0.0.0", "1.a.0", "1.0.0-", ""])
    func notVersions(tag: String) {
        #expect(SemanticVersion(tag: tag) == nil)
    }

    @Test("for-each-ref lines give the tag, its date and the commit an annotated tag peels to")
    func parsesForEachRef() {
        let output = "1.0.0\t1735732800\taaaa\t\n1.1.0\t1748779200\ttagobject\tcommitbbbb\nwarning: noise\n"
        #expect(DependencyTag.parse(output) == [
            DependencyTag(name: "1.0.0", date: 1_735_732_800, revision: "aaaa"),
            DependencyTag(name: "1.1.0", date: 1_748_779_200, revision: "commitbbbb"),
        ])
    }

    @Test("Locations compare without file://, a trailing slash or .git, and case")
    func normalisedLocations() {
        #expect(CutoffResolution.normalised("file:///tmp/Dep/") == CutoffResolution.normalised("/tmp/dep"))
        #expect(CutoffResolution.normalised("https://github.com/a/B.git") == "https://github.com/a/b")
    }

    @Test("The header names the cutoff in EX-10's words, then the pins sorted, then what was not met")
    func disclosures() throws {
        let cutoff = try #require(Self.march14)
        let outcome = CutoffOutcome(
            cutoff: cutoff,
            pins: [
                ResolvedPin(identity: "a", location: "/a", version: "1.0.0", branch: nil, revision: "0123456789"),
                ResolvedPin(identity: "b", location: "/b", version: nil, branch: "main", revision: "abcdef0123"),
            ],
            unmet: ["c"]
        )
        let lines = outcome.disclosures(revision: .base)
        #expect(lines == [
            "base resolved: cutoff 2025-03-14 (no Package.resolved)",
            "base pins under the cutoff: a 1.0.0, b branch main (abcdef0) (EX-10)",
            "base: cutoff 2025-03-14 could not be met for c: no version tagged by then satisfied the manifests "
                + "within 3 rounds, so they keep the version SwiftPM chose (EX-10)",
        ])
        var failed = CutoffOutcome(cutoff: cutoff)
        failed.failure = "swift package resolve failed"
        for line in lines + failed.disclosures(revision: .head) {
            #expect(DenyList.violations(in: line).isEmpty)
        }
    }

    @Test("A failed resolve is not reported as a resolved cutoff: no 'resolved: cutoff' line, no arm stamp")
    func failedResolveIsNotACutoff() throws {
        let cutoff = try #require(Self.march14)
        var failed = CutoffOutcome(cutoff: cutoff)
        failed.failure = "swift package resolve failed"
        #expect(failed.disclosures(revision: .base) == [
            "base has no Package.resolved; cutoff 2025-03-14 not applied: swift package resolve failed, "
                + "so the build resolved dependencies itself (EX-10)",
        ])
        #expect(!failed.disclosures(revision: .base).contains { $0.contains("resolved: cutoff") })
        let applied = CutoffOutcome(cutoff: cutoff)
        let cutoffs: [Revision: CutoffOutcome] = [.base: failed, .head: applied]
        for arm in [Arm.r00, .r01] {
            let stamped = SwiftMatrixPipeline.withCutoff(ArmResult(arm: arm, status: .ran), cutoffs: cutoffs)
            #expect(stamped.resolutionCutoff == nil)
        }
        for arm in [Arm.r11, .r10] {
            let stamped = SwiftMatrixPipeline.withCutoff(ArmResult(arm: arm, status: .ran), cutoffs: cutoffs)
            #expect(stamped.resolutionCutoff == "2025-03-14")
        }
    }

    @Test("A rewritten Package.resolved keeps SwiftPM's other fields and changes only the moved pin's state")
    func rewritesResolvedFile() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("td-review-cutoff-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let path = directory.appendingPathComponent("Package.resolved").path
        let original = """
            {"originHash": "abc", "pins": [
              {"identity": "dep", "kind": "remoteSourceControl", "location": "https://example.invalid/dep.git",
               "state": {"revision": "new", "version": "1.1.0"}},
              {"identity": "other", "kind": "remoteSourceControl", "location": "https://example.invalid/other",
               "state": {"branch": "main", "revision": "tip"}}
            ], "version": 3}
            """
        try Data(original.utf8).write(to: URL(fileURLWithPath: path))
        var file = try #require(ResolvedFile(path: path))
        var moved = try #require(file.pins["dep"])
        moved.version = "1.0.0"
        moved.revision = "old"
        file.update(["dep": moved])
        try file.write(to: path)
        let reread = try #require(ResolvedFile(path: path))
        #expect(reread.pins["dep"]?.version == "1.0.0")
        #expect(reread.pins["dep"]?.revision == "old")
        #expect(reread.pins["other"]?.branch == "main")
        let text = try String(contentsOfFile: path, encoding: .utf8)
        #expect(text.contains("\"originHash\" : \"abc\""))
        #expect(text.contains("remoteSourceControl"))
    }
}
