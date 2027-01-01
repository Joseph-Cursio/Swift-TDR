import Foundation
@testable import TDReviewCorpus

/// Drawn pull requests, draws and SwiftPM sources for the fetch and screen tests.
enum ScreenFixtures {
    static let databaseId = 4_242

    static func drawn(
        _ number: Int,
        merge: String,
        parents: [String] = [],
        head: String = String(repeating: "0", count: 40),
        commits: Int = 1,
        databaseId: Int = databaseId
    ) -> DrawnPullRequest {
        DrawnPullRequest(
            id: "owner/repo#\(number)",
            databaseId: databaseId,
            number: number,
            url: "https://github.com/owner/repo/pull/\(number)",
            mergedDay: CorpusDay("2026-06-01") ?? CorpusDay(daysSinceEpoch: 0),
            mergeCommit: merge,
            mergeParents: parents,
            headRefOid: head,
            baseRefOid: String(repeating: "0", count: 40),
            commitCount: commits,
            inclusion: InclusionIntegers(reposDrawn: 1, reposInSplit: 1, prsDrawnInRepo: 1, prsAvailableInRepo: 1)
        )
    }

    static func draw(_ name: String, prs: [DrawnPullRequest]) -> DrawDocument {
        let ids = Set(prs.map(\.databaseId)).sorted()
        return DrawDocument(
            name: name,
            split: .tuning,
            seed: "seed",
            repoCount: ids.count,
            perRepo: prs.count,
            reposInSplit: ids.count,
            packagelistCommit: String(repeating: "b", count: 40),
            frameSha256: String(repeating: "f", count: 64),
            revidCommit: String(repeating: "a", count: 40),
            ruleTable: "0123456789ab",
            repos: ids.map { id in
                DrawRepo(
                    databaseId: id,
                    nameWithOwner: "owner/repo\(id)",
                    rankHash: "hash\(id)",
                    prsAvailable: prs.count { $0.databaseId == id },
                    prsDrawn: prs.count { $0.databaseId == id }
                )
            },
            prs: prs
        )
    }

    /// Writes `draw` with its ledger entry, as `corpus draw` leaves it.
    static func record(_ draw: DrawDocument, in store: CorpusStore) throws {
        try store.writeDraw(draw)
        let entry = LedgerEntry(
            name: draw.name, split: draw.split, seed: draw.seed, repos: draw.repoCount, perRepo: draw.perRepo,
            asOf: CorpusFixtures.asOf, frameSha256: draw.frameSha256, revidCommit: draw.revidCommit,
            revidDirty: false, ruleTable: draw.ruleTable, opened: false
        )
        try store.writeLedger(try store.readLedger().appending(entry))
    }

    static let manifest = """
        // swift-tools-version:6.0
        import PackageDescription

        let package = Package(
            name: "Calc",
            targets: [
                .target(name: "Lib"),
                .testTarget(name: "LibTests", dependencies: ["Lib"]),
            ]
        )
        """

    /// A manifest whose targets are computed, so it is not static (D19).
    static let dynamicManifest = """
        // swift-tools-version:6.0
        import PackageDescription

        let names = ["Lib"]
        let package = Package(
            name: "Calc",
            targets: names.map { .target(name: $0) } + [.testTarget(name: "LibTests", dependencies: ["Lib"])]
        )
        """

    static let library = """
        public func add(_ left: Int, _ right: Int) -> Int { left + right }
        """

    static let baseTests = """
        import Testing
        @testable import Lib

        @Suite struct MathTests {
            @Test func addsSmall() {
                #expect(add(1, 2) == 3)
            }

            @Test func addsLarge() {
                #expect(add(100, 200) == 300)
            }

            @Test func addsZero() {
                #expect(add(0, 0) == 0)
            }
        }
        """

    /// `addsLarge` dropped, `addsZero`'s assertion loosened, `addsNegative` new.
    static let headTests = """
        import Testing
        @testable import Lib

        @Suite struct MathTests {
            @Test func addsSmall() {
                #expect(add(1, 2) == 3)
            }

            @Test func addsZero() {
                #expect(add(0, 0) >= 0)
            }

            @Test func addsNegative() {
                #expect(add(-1, -2) == -3)
            }
        }
        """

    /// ``manifest`` with swift-property-based added to the test target.
    static let propertyManifest = """
        // swift-tools-version:6.0
        import PackageDescription

        let package = Package(
            name: "Calc",
            dependencies: [.package(url: "https://github.com/x-sheep/swift-property-based.git", exact: "2.0.1")],
            targets: [
                .target(name: "Lib"),
                .testTarget(
                    name: "LibTests",
                    dependencies: ["Lib", .product(name: "PropertyBased", package: "swift-property-based")]
                ),
            ]
        )
        """

    /// One property test (D16: its body calls `propertyCheck`).
    static let propertyTests = """
        import PropertyBased
        import Testing
        @testable import Lib

        @Suite struct PropertyTests {
            @Test func addsZero() async {
                await propertyCheck(input: Gen.int()) { value in
                    #expect(add(value, 0) == value)
                }
            }
        }
        """
}
