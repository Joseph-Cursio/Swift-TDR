import Foundation
import TDReviewCore
@testable import TDReviewSwiftProfile
import Testing

/// E145 through the real pipeline (#77): a test that can't compile with the other commit's code is left out alone when
/// that lets the rest of its file compile, and its whole file is left out when it doesn't. Builds both commits, so it
/// runs only with `TD_REVIEW_E2E=1`.
@Suite(
    "A test that does not compile is left out alone where it can be (EX-4, E145, TD_REVIEW_E2E=1)",
    .enabled(if: ProcessInfo.processInfo.environment["TD_REVIEW_E2E"] == "1"),
    .serialized
)
struct LeftOutTestEndToEndTests {
    private static let manifest = """
        // swift-tools-version: 6.0
        import PackageDescription
        let package = Package(
            name: "Ledger",
            platforms: [.macOS(.v14)],
            targets: [.target(name: "Ledger"), .testTarget(name: "LedgerTests", dependencies: ["Ledger"])]
        )
        """

    private static let oldCode = """
        public func label(_ cents: Int) -> String { "\\(cents / 100).\\(cents % 100)" }
        """

    private static let newCode = """
        public func label(_ cents: Int) -> String {
            "\\(cents / 100)." + (cents % 100 < 10 ? "0" : "") + "\\(cents % 100)"
        }
        public func isZero(_ cents: Int) -> Bool { cents == 0 }
        """

    private static let imports = "import Testing\nimport Ledger\n\n"
    private static let tens = "@Test func tens() { #expect(label(1250) == \"12.50\") }\n"
    private static let fix = "@Test func centsHaveTwoDigits() { #expect(label(1205) == \"12.05\") }\n"
    private static let isZero = "@Test func nothingIsZero() { #expect(isZero(0)) }\n"

    /// Runs tier 2 on a base and a head that each have `base`'s or `head`'s files, by path.
    private static func report(
        base: [String: String], head: [String: String], repairRounds: Int = 5
    ) throws -> MatrixReport {
        let fixture = try PackageRepositoryFixture()
        defer { fixture.remove() }
        try fixture.write("Package.swift", manifest)
        try fixture.write("Sources/Ledger/Ledger.swift", oldCode)
        for (path, text) in base {
            try fixture.write(path, text)
        }
        let old = try fixture.commit("base")
        try fixture.write("Sources/Ledger/Ledger.swift", newCode)
        for (path, text) in head {
            try fixture.write(path, text)
        }
        let new = try fixture.commit("head")
        let scratch = FileManager.default.temporaryDirectory
            .appendingPathComponent("td-review-e145-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: scratch) }
        var settings = ArmSettings(scratchRoot: scratch.path)
        settings.repairRounds = repairRounds
        let request = MatrixRequest(
            repository: fixture.repository,
            selection: RevisionSelection(base: old, baseSelection: "given", head: new, headSelection: "given"),
            packagePrefix: "", tier: .two, settings: settings, toolVersion: "test"
        )
        return try SwiftMatrixPipeline.run(request)
    }

    /// A row's cells in `arms`, by test name.
    private static func cells(_ report: MatrixReport, _ arm: Arm) -> [String: String] {
        Dictionary(report.rows.map { ($0.key.name, $0.outcome(arm)?.label ?? "none") }) { first, _ in first }
    }

    private static func repair(_ report: MatrixReport, _ arm: Arm) -> RepairReport? {
        report.arms.first { $0.arm == arm }?.repair
    }

    private static let labelTests = "Tests/LedgerTests/LabelTests.swift"

    @Test("The issue's example: the test of the fix demonstrates it beside the test of a new function")
    func fixBesideNewFunction() throws {
        let report = try Self.report(
            base: [Self.labelTests: Self.imports + Self.tens],
            head: [Self.labelTests: Self.imports + Self.tens + Self.fix + Self.isZero]
        )
        let old = Self.cells(report, .r01)
        #expect(old["centsHaveTwoDigits()"] == "FAIL@A")
        #expect(old["nothingIsZero()"] == "DNC(unit)")
        let row = try #require(report.rows.first { $0.key.name == "centsHaveTwoDigits()" })
        #expect(row.verdict?.primary == .n01)
        #expect(row.cell(.r01)?.issues.first?.location?.line == 5)
        let repair = try #require(Self.repair(report, .r01))
        #expect(repair.leftOut == [LeftOutTest(test: "LedgerTests/nothingIsZero()", file: Self.labelTests)])
        #expect(repair.excluded.isEmpty)
        let issue = try #require(report.rows.first { $0.key.name == "nothingIsZero()" }?.cell(.r01)?.issues.first)
        #expect(issue.details == ["\(Self.labelTests):6: cannot find 'isZero' in scope"])
    }

    @Test("An error in a helper of the file leaves the whole file out, and the other tests' cells say so")
    func errorInHelper() throws {
        let helper = "func zero() -> Bool { isZero(0) }\n@Test func usesHelper() { #expect(zero()) }\n"
        let report = try Self.report(
            base: [Self.labelTests: Self.imports + Self.tens],
            head: [Self.labelTests: Self.imports + Self.tens + Self.fix + helper]
        )
        #expect(Self.cells(report, .r01)["centsHaveTwoDigits()"] == "DNC(collateral)")
        #expect(Self.repair(report, .r01)?.excluded == [Self.labelTests])
        let issue = try #require(report.rows.first { $0.key.name == "centsHaveTwoDigits()" }?.cell(.r01)?.issues.first)
        #expect(issue.message.contains("for an error in code outside its tests"))
        #expect(issue.details == ["\(Self.labelTests):6: cannot find 'isZero' in scope"])
        #expect(report.disclosures.contains { $0.hasPrefix("3 test(s) read DNC(collateral): they could be judged") })
    }

    @Test("A left-out test that other code names leaves the whole file out, for the author's own error")
    func testNamedByItsFile() throws {
        let list = "let count = [nothingIsZero].count\n"
        let disclosure = "1 file(s) were emptied since other code needs a test that would have been left out"
        let report = try Self.report(
            base: [Self.labelTests: Self.imports + Self.tens],
            head: [Self.labelTests: Self.imports + Self.tens + Self.fix + Self.isZero + list]
        )
        let old = Self.cells(report, .r01)
        #expect(old["centsHaveTwoDigits()"] == "DNC(collateral)")
        #expect(old["nothingIsZero()"] == "DNC(unit)")
        let repair = try #require(Self.repair(report, .r01))
        #expect(repair.excluded == [Self.labelTests] && repair.leftOut.isEmpty)
        #expect(repair.wholeFiles == [WholeFileRepair(files: [Self.labelTests])])
        let issue = try #require(report.rows.first { $0.key.name == "centsHaveTwoDigits()" }?.cell(.r01)?.issues.first)
        #expect(issue.message.contains("for an error in LedgerTests/nothingIsZero()"))
        #expect(issue.details == ["\(Self.labelTests):6: cannot find 'isZero' in scope"])
        #expect(report.disclosures.contains { $0.hasPrefix(disclosure) })
    }

    private static let xctest = "import XCTest\nimport Ledger\n\n"

    @Test("A deleted test that names a left-out one reads DNC(collateral), so it isn't said to go with its API")
    func deletedTestNeedsLeftOutTest() throws {
        func file(_ last: String) -> String {
            Self.xctest + "class BaseTests: XCTestCase {\n"
                + "    func testLabel() { XCTAssertEqual(legacy(), 1) }\n}\n"
                + "final class TensTests: BaseTests {\n\(last)}\n"
        }
        let report = try Self.report(
            base: [
                "Sources/Ledger/Old.swift": "public func legacy() -> Int { 1 }\n",
                Self.labelTests: file("    override func testLabel() { XCTAssertEqual(label(1250), \"12.50\") }\n"),
            ],
            head: [
                "Sources/Ledger/Old.swift": "\n",
                Self.labelTests: Self.xctest + "final class TensTests: XCTestCase {}\n",
            ]
        )
        let row = try #require(report.rows.first { $0.key.description == "LedgerTests.TensTests/testLabel" })
        #expect(row.outcome(.r10)?.label == "DNC(collateral)")
        #expect(row.verdict?.primary == .gate)
    }

    @Test("An override that doesn't compile at head reads so, and the inherited test doesn't run in its place")
    func overrideAtHead() throws {
        let file = Self.xctest + "class BaseTests: XCTestCase {\n"
            + "    func testLabel() { XCTAssertEqual(label(1250), \"12.50\") }\n}\n"
            + "final class OldTests: BaseTests {\n    override func testLabel() { XCTAssertEqual(legacy(), 1) }\n}\n"
        let report = try Self.report(
            base: ["Sources/Ledger/Old.swift": "public func legacy() -> Int { 1 }\n", Self.labelTests: file],
            head: ["Sources/Ledger/Old.swift": "\n"]
        )
        let row = try #require(report.rows.first { $0.key.description == "LedgerTests.OldTests/testLabel" })
        #expect(row.outcome(.r11)?.label == "DNC(unit)")
        #expect(row.verdict?.primary == .u08)
    }

    @Test("When the rest doesn't link without the test, whole files are left out, and the header says why")
    func linkError() throws {
        let missing = "@_silgen_name(\"$s6Ledger6isZeroySbSiF\") func zero(_ cents: Int) -> Bool\n"
        let report = try Self.report(
            base: [Self.labelTests: Self.imports + Self.tens],
            head: [
                Self.labelTests: Self.imports + Self.tens + Self.fix + Self.isZero + missing
                    + "@Test func linked() { #expect(zero(0)) }\n",
            ]
        )
        #expect(Self.repair(report, .r01)?.wholeFiles.map(\.buildFailure) == ["link error"])
        #expect(Self.cells(report, .r01)["centsHaveTwoDigits()"] == "DNC(collateral)")
        #expect(report.disclosures.contains { $0.contains("leaving single tests out gave no build: link error") })
        #expect(!report.disclosures.contains { $0.contains("in a file of its own") })
    }

    @Test("Another file's tests still run on a helper of the file that a test was left out of")
    func helperKept() throws {
        let other = "Tests/LedgerTests/OtherTests.swift"
        let helper = "func text(_ cents: Int) -> String { label(cents) }\n"
        let report = try Self.report(
            base: [Self.labelTests: Self.imports + Self.tens],
            head: [
                Self.labelTests: Self.imports + helper + Self.isZero + Self.tens,
                other: Self.imports + "@Test func viaHelper() { #expect(text(1205) == \"12.05\") }\n",
            ]
        )
        #expect(Self.cells(report, .r01)["viaHelper()"] == "FAIL@A")
    }

    @Test("Tests that call one another are left out with their file, within the round limit, and the other files run")
    func fallsBackToWholeFiles() throws {
        // Leaving one out would break the next, and so on: more rounds than there are.
        let chain = Self.isZero + "@Test func two() { nothingIsZero() }\n@Test func three() { two() }\n"
            + "@Test func four() { three() }\n"
        let other = "Tests/LedgerTests/OtherTests.swift"
        let report = try Self.report(
            base: [Self.labelTests: Self.imports + Self.tens],
            head: [Self.labelTests: Self.imports + Self.tens + chain, other: Self.imports + Self.fix],
            repairRounds: 2
        )
        let old = Self.cells(report, .r01)
        #expect(old["centsHaveTwoDigits()"] == "FAIL@A")
        #expect(old["nothingIsZero()"] == "DNC(unit)")
        #expect(old["four()"] == "DNC(collateral)")
        let repair = try #require(Self.repair(report, .r01))
        #expect(repair.failedTargets.isEmpty && repair.leftOut.isEmpty)
        #expect(repair.excluded == [Self.labelTests])
        // The file was written back and then emptied, not left with a part of its tests.
        #expect(Self.cells(report, .r11).values.allSatisfy { $0 == "PASS" })
    }

    @Test("A test left out at head stays out when its tree is written again for the partner's run")
    func leftOutAtHead() throws {
        let old = "@Test func stale() { #expect(label(cents: 1) == \"\") }\n"
        let report = try Self.report(
            base: [
                "Sources/Ledger/Old.swift": "public func label(cents: Int) -> String { \"\" }\n",
                Self.labelTests: Self.imports + old + Self.tens,
            ],
            head: ["Sources/Ledger/Old.swift": "\n", Self.labelTests: Self.imports + old + Self.tens + Self.fix]
        )
        let new = Self.cells(report, .r11)
        #expect(new["stale()"] == "DNC(unit)")
        #expect(new["tens()"] == "PASS" && new["centsHaveTwoDigits()"] == "PASS")
        #expect(Self.cells(report, .r01)["centsHaveTwoDigits()"] == "FAIL@A")
        let stale = try #require(report.rows.first { $0.key.name == "stale()" })
        #expect(stale.verdict?.primary == .u08)
    }
}
