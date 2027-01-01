import Foundation
import TDReviewCore
@testable import TDReviewSwiftProfile
import Testing

/// CL-7 and WL-1 end to end: a tiny package between two commits, read from git objects only.
@Suite("Linkage end to end: production hunks and [static] links from two commits (CL-7, WL-1)")
struct SwiftLinkageEndToEndTests {
    private static let prefix = "Packages/Ledger"

    private static let manifest = """
        // swift-tools-version:6.0
        import PackageDescription

        let package = Package(
            name: "Ledger",
            products: [.library(name: "Ledger", targets: ["Ledger"])],
            targets: [
                .target(name: "Ledger"),
                .target(name: "TestKit", dependencies: ["Ledger"]),
                .testTarget(name: "LedgerTests", dependencies: ["TestKit"]),
            ]
        )
        """

    private static func money(_ rounding: String) -> String {
        """
        public struct Money {
            public var cents: Int
            public init(cents: Int) { self.cents = cents }
            public func rounded() -> Money {
                Money(cents: \(rounding))
            }
        }
        """
    }

    private static let builders = """
        import Ledger

        public func roundedSample() -> Money {
            Money(cents: 150).rounded()
        }
        """

    private static func tests(_ extra: String) -> String {
        """
        import Testing
        import TestKit
        @testable import Ledger

        @Suite struct MoneyTests {
            @Test func rounds() {
                #expect(roundedSample().cents == 200)
            }

            @Test func keepsCents() {
                #expect(Money(cents: 1).cents == 1)
            }
        \(extra)
        }
        """
    }

    private static let legacyTest = """
            @Test func usesLegacy() {
                #expect(legacyRate() == 1)
            }
        """

    private static let feeTest = """
            @Test func chargesFee() {
                #expect(Fee(amount: 2).amount == 2)
            }
        """

    /// Builds the two commits and runs the linkage.
    private static func build() throws -> LinkageReport {
        let fixture = try PackageRepositoryFixture()
        defer { fixture.remove() }
        try fixture.write("\(prefix)/Package.swift", manifest)
        try fixture.write("\(prefix)/Sources/Ledger/Money.swift", money("cents / 100 * 100"))
        try fixture.write("\(prefix)/Sources/Ledger/Legacy.swift", "public func legacyRate() -> Int { 1 }\n")
        try fixture.write("\(prefix)/Sources/TestKit/Builders.swift", builders)
        try fixture.write("\(prefix)/Tests/LedgerTests/MoneyTests.swift", tests(legacyTest))
        let base = try fixture.commit("base")

        try fixture.write("\(prefix)/Sources/Ledger/Money.swift", money("(cents + 50) / 100 * 100"))
        try fixture.delete("\(prefix)/Sources/Ledger/Legacy.swift")
        try fixture.write("\(prefix)/Sources/Ledger/Fee.swift", "public struct Fee {\n    public var amount: Int\n}\n")
        try fixture.write("\(prefix)/Tests/LedgerTests/MoneyTests.swift", tests(feeTest))
        let head = try fixture.commit("head")

        let analysis = try SwiftClassification.analyze(
            repository: fixture.repository, base: base, head: head, packagePrefix: prefix
        )
        let input = SwiftLinkageInput(
            repository: fixture.repository, base: base, head: head, packagePrefix: prefix, analysis: analysis
        )
        return try SwiftLinkage.build(input)
    }

    private static func key(_ name: String) -> TestKey {
        TestKey(module: "LedgerTests", suitePath: ["MoneyTests"], name: name)
    }

    @Test("Added, deleted and modified production files give hunks with their modules and symbols")
    func hunks() throws {
        let report = try Self.build()
        #expect(report.state == .built)
        #expect(report.hunks.map(\.id.description) == [
            "Sources/Ledger/Fee.swift:1-3", "Sources/Ledger/Legacy.swift:1-1 (removed)",
            "Sources/Ledger/Money.swift:5-5",
        ])
        #expect(report.hunks.map(\.change) == [.added, .deleted, .modified])
        #expect(report.hunks.allSatisfy { $0.module == "Ledger" })
        #expect(report.hunks.map { $0.baseSymbols.map(\.name) } == [[], ["legacyRate"], ["rounded"]])
        #expect(report.hunks.map { $0.headSymbols.map(\.name) } == [["Fee", "amount"], [], ["rounded"]])
        #expect(report.moduleReach == ModuleReach(reach: ["LedgerTests": ["Ledger"]]))
        #expect(report.disclosures.isEmpty)
    }

    @Test("Rows link through a test-support helper, the dropped base version and the new head version")
    func links() throws {
        let report = try Self.build()
        let money = HunkID(path: "Sources/Ledger/Money.swift", start: 5, end: 5)
        let legacy = HunkID(path: "Sources/Ledger/Legacy.swift", start: 1, end: 1, removed: true)
        let fee = HunkID(path: "Sources/Ledger/Fee.swift", start: 1, end: 3)
        // Each entry names its row's class, so a D2 collision's Dropped and New rows keep their own links.
        #expect(report.rows.first?.changeClass == .new)
        #expect(report.rows.last?.changeClass == .dropped)
        #expect(report.rows.map { RowHunkLinks(key: $0.key, links: $0.links) } == [
            RowHunkLinks(key: Self.key("chargesFee()"), links: [
                HunkLink(hunk: fee, via: .static, sides: [.head], symbols: ["Fee", "amount"]),
            ]),
            RowHunkLinks(key: Self.key("rounds()"), links: [
                HunkLink(hunk: money, via: .static, sides: [.base, .head], symbols: ["rounded"]),
            ]),
            RowHunkLinks(key: Self.key("usesLegacy()"), links: [
                HunkLink(hunk: legacy, via: .static, sides: [.base], symbols: ["legacyRate"]),
            ]),
        ])
        #expect(report.links(of: Self.key("keepsCents()")).isEmpty)
    }

    @Test("Two builds encode byte-identical JSON (NFR-1)")
    func deterministic() throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let first = try encoder.encode(Self.build())
        let second = try encoder.encode(Self.build())
        #expect(first == second)
    }
}
