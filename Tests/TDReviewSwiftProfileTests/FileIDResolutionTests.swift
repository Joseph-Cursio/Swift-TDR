import Foundation
import TDReviewCore
@testable import TDReviewSwiftProfile
import Testing

/// NO-2, NO-3, E90: an issue path spelled the `#fileID` way (`<Module>/<File>.swift`) names the
/// test file it identifies in the test's own target (swift-async-algorithms PR 451, issue #10).
@Suite("#fileID-spelled issue paths name the test file (NO-2, NO-3, E90)")
struct FileIDResolutionTests {
    /// `T.A/testX` declared at lines 10–14 of `Tests/T/A.swift`, with setup code at lines 3–5.
    private static let key = TestKey(module: "T", suitePath: ["A"], name: "testX")

    private static func locator(_ testFiles: [String: String]) -> FailureSiteLocator {
        FailureSiteLocator(
            entries: [
                InventoryEntry(
                    key: key, file: "Tests/T/A.swift", span: LineSpan(start: 10, end: 14),
                    framework: "xctest", bodyHash: "h"
                ),
            ],
            setupSpans: ["Tests/T/A.swift": [LineSpan(start: 3, end: 5)]],
            fileIDs: FileIDIndex(testFiles: testFiles)
        )
    }

    /// Target `T` with `A.swift` and a support file; target `U` also has an `A.swift`.
    private static let unique = locator([
        "Tests/T/A.swift": "T", "Tests/T/Support/Asserts.swift": "T", "Tests/U/A.swift": "U",
    ])
    /// The layout gives target `T` two files named `A.swift`; SwiftPM compiles one of them.
    private static let shared = locator(["Tests/T/A.swift": "T", "Tests/T/Nested/A.swift": "T"])

    @Test("The index resolves a unique name of the module and keeps every other path")
    func index() {
        let index = FileIDIndex(testFiles: [
            "Tests/T/A.swift": "T", "Tests/T/Sub/B.swift": "T", "Tests/T/C.swift": "T",
            "Tests/T/Other/C.swift": "T", "Tests/U/A.swift": "U",
        ])
        #expect(index.packagePath("T/A.swift", module: "T") == "Tests/T/A.swift")
        #expect(index.packagePath("T/B.swift", module: "T") == "Tests/T/Sub/B.swift")
        #expect(index.packagePath("U/A.swift", module: "U") == "Tests/U/A.swift")
        // Ambiguous in its module: kept as spelled.
        #expect(index.packagePath("T/C.swift", module: "T") == "T/C.swift")
        // Another module's file ID, an unknown name, directories, or a path that is not a file ID.
        #expect(index.packagePath("U/A.swift", module: "T") == "U/A.swift")
        #expect(index.packagePath("T/Missing.swift", module: "T") == "T/Missing.swift")
        #expect(index.packagePath("T/Sub/B.swift", module: "T") == "T/Sub/B.swift")
        #expect(index.packagePath("Tests/T/A.swift", module: "T") == "Tests/T/A.swift")
        #expect(index.packagePath("/w/Tests/T/A.swift", module: "T") == "/w/Tests/T/A.swift")
        #expect(index.packagePath("T/", module: "T") == "T/")
        #expect(FileIDIndex.empty.packagePath("T/A.swift", module: "T") == "T/A.swift")
    }

    @Test("A test target rooted at the package root keeps its own package paths")
    func rootedTarget() {
        let index = FileIDIndex(testFiles: ["T/A.swift": "T", "T/Sub/A.swift": "T", "T/B.swift": "T"])
        #expect(index.packagePath("T/A.swift", module: "T") == "T/A.swift")
        #expect(index.packagePath("T/B.swift", module: "T") == "T/B.swift")
    }

    @Test("The index places a revision's paths by its layout: test-target Swift files only")
    func indexFromLayout() {
        let paths = [
            "Package.swift", "Sources/Lib/A.swift", "Tests/T/A.swift", "Tests/T/Fixtures/B.json",
            "Tests/U/B.swift", "Tests/U/Deep/C.swift",
        ]
        let index = FileIDIndex(paths: paths, layout: .conventional)
        #expect(index.packagePath("T/A.swift", module: "T") == "Tests/T/A.swift")
        #expect(index.packagePath("U/C.swift", module: "U") == "Tests/U/Deep/C.swift")
        #expect(index.packagePath("Lib/A.swift", module: "Lib") == "Lib/A.swift")
        #expect(index.packagePath("T/B.json", module: "T") == "T/B.json")
    }

    @Test("NO-3: a file ID in the test body is an assertion, in setup is setup")
    func locatorSites() {
        #expect(Self.unique.site(of: IssueLocation(path: "T/A.swift", line: 12), test: Self.key, file: "T/A.swift")
            == .assertion)
        #expect(Self.unique.site(
            of: IssueLocation(path: "T/A.swift", line: 12), test: Self.key, file: "Tests/T/A.swift"
        ) == .assertion)
        #expect(Self.unique.site(of: IssueLocation(path: "T/A.swift", line: 4), test: Self.key, file: nil) == .setup)
        #expect(Self.unique.site(of: IssueLocation(path: "T/A.swift", line: 40), test: Self.key, file: "T/A.swift")
            == .outside)
        // Another module's file of the same name is not the test's file.
        let other = TestKey(module: "U", suitePath: ["A"], name: "testX")
        #expect(Self.unique.site(of: IssueLocation(path: "U/A.swift", line: 12), test: other, file: "U/A.swift")
            == .outside)
    }

    /// The reading of `T.A/testX` failing with one console issue at `path:line`.
    private func reading(path: String, line: Int, locator: FailureSiteLocator) throws -> CellResult? {
        let xunit = #"<testsuites><testsuite><testcase classname="T.A" name="testX">"#
            + #"<failure message="failure"></failure></testcase></testsuite></testsuites>"#
        let console = [
            "\(path):\(line): error: -[T.A testX] : failed - Validation failure:",
            "Test Case '-[T.A testX]' failed (0.089 seconds).",
            "\t Executed 1 test, with 1 failure (0 unexpected) in 0.089 (0.089) seconds",
        ]
        let reader = XCTestResultReader(packageRoot: "/w", locator: locator, dialect: .darwin)
        return try reader.read(xunit: Data(xunit.utf8), console: console.joined(separator: "\n")).tests.first?.cell
    }

    @Test("NO-2, NO-3: an XCTest issue at `T/A.swift` in the body reads FAIL@A at the package path")
    func xctestFileID() throws {
        let cell = try #require(try reading(path: "T/A.swift", line: 12, locator: Self.unique))
        #expect(cell.outcome == .fail(site: .assertion))
        #expect(cell.issues.first?.location == IssueLocation(path: "Tests/T/A.swift", line: 12))
        #expect(cell.issues.first?.site == .assertion)
        // The absolute spelling still reads as before.
        let absolute = try #require(try reading(path: "/w/Tests/T/A.swift", line: 12, locator: Self.unique))
        #expect(absolute.outcome == .fail(site: .assertion))
        #expect(absolute.issues.first?.location == IssueLocation(path: "Tests/T/A.swift", line: 12))
    }

    @Test("E90: of two files with the name, the file ID is the one that declares the test that ran")
    func xctestSharedFileID() throws {
        let cell = try #require(try reading(path: "T/A.swift", line: 12, locator: Self.shared))
        #expect(cell.outcome == .fail(site: .assertion))
        #expect(cell.issues.first?.location == IssueLocation(path: "Tests/T/A.swift", line: 12))
        // The same file, outside the test's lines.
        let outside = try #require(try reading(path: "T/A.swift", line: 40, locator: Self.shared))
        #expect(outside.outcome == .fail(site: .outside))
        #expect(Self.shared.site(of: IssueLocation(path: "T/A.swift", line: 4), test: Self.key, file: nil) == .setup)
    }

    private static let threeFiles = FileIDIndex(testFiles: [
        "Tests/T/A.swift": "T", "Tests/T/Nested/A.swift": "T", "Tests/T/B.swift": "T",
    ])

    private static func entry(_ file: String, _ start: Int = 10, _ end: Int = 14) -> InventoryEntry {
        InventoryEntry(
            key: key, file: file, span: LineSpan(start: start, end: end), framework: "xctest", bodyHash: "h"
        )
    }

    /// The test's one failure, at a line of the file that `T/A.swift` names.
    private func sharedFailure(line: Int, locator: FailureSiteLocator) throws -> CellResult {
        let cell = try #require(try reading(path: "T/A.swift", line: line, locator: locator))
        #expect(cell.issues.first?.location == IssueLocation(path: "T/A.swift", line: line), "as spelled")
        return cell
    }

    @Test("E90: a failure in a file that shares its name is outside a test that a third file declares")
    func thirdFile() throws {
        for entries in [
            [Self.entry("Tests/T/B.swift")],
            // One of the two declares the test too, so either may be the file that was left out.
            [Self.entry("Tests/T/B.swift"), Self.entry("Tests/T/A.swift")],
        ] {
            let locator = FailureSiteLocator(entries: entries, setupSpans: [:], fileIDs: Self.threeFiles)
            #expect(try sharedFailure(line: 12, locator: locator).outcome == .fail(site: .outside))
        }
    }

    @Test("E90: when both files of the name declare the test, the site is the one the line has in both")
    func bothDeclare() throws {
        let files = ["Tests/T/A.swift", "Tests/T/Nested/A.swift"]
        let locator = FailureSiteLocator(
            entries: [Self.entry(files[0]), Self.entry(files[1], 11, 20)],
            setupSpans: [files[0]: [LineSpan(start: 3, end: 5)], files[1]: [LineSpan(start: 2, end: 4)]],
            fileIDs: Self.threeFiles
        )
        let sites: [Int: FailureSite] = [
            12: .assertion, 4: .setup, 10: .outside, 18: .outside, 5: .outside, 30: .outside,
        ]
        for (line, site) in sites {
            #expect(try sharedFailure(line: line, locator: locator).outcome == .fail(site: site))
        }
    }

    @Test("E90: of two files with the name, one that declares a helper the test folds is the one compiled (E106)")
    func foldedHelperFile() throws {
        var entry = Self.entry("Tests/T/B.swift")
        entry.fold = AssertionFold(
            helpers: [
                FoldedHelper(
                    name: "A.check", file: "Tests/T/Nested/A.swift", span: LineSpan(start: 6, end: 8), textHash: "t"
                ),
            ],
            hash: "f", body: BodyFacts()
        )
        let locator = FailureSiteLocator(entries: [entry], setupSpans: [:], fileIDs: Self.threeFiles)
        for (line, site) in [7: FailureSite.assertion, 12: .outside] {
            let cell = try #require(try reading(path: "T/A.swift", line: line, locator: locator))
            #expect(cell.outcome == .fail(site: site))
            #expect(cell.issues.first?.location == IssueLocation(path: "Tests/T/Nested/A.swift", line: line))
        }
    }

    @Test("NO-3: a Swift Testing file ID (file path outside the root) in the body reads FAIL@A")
    func swiftTestingFileID() throws {
        let streamKey = TestKey(module: "LibTests", suitePath: ["S"], name: "t()")
        let streamLocator = FailureSiteLocator(
            entries: [
                InventoryEntry(
                    key: streamKey, file: SyntheticStream.file, span: LineSpan(start: 10, end: 14),
                    framework: "swift-testing", bodyHash: "h"
                ),
            ],
            setupSpans: [:],
            fileIDs: FileIDIndex(testFiles: [SyntheticStream.file: "LibTests"])
        )
        let testID = SyntheticStream.id("t()", line: 10)
        let lines = SyntheticStream.process(
            records: [SyntheticStream.suite(), SyntheticStream.function("t()", line: 10)],
            events: [
                SyntheticStream.event("testStarted", testID),
                SyntheticStream.issue(testID, failure: true, at: SyntheticStream.location(line: 12, column: 9)),
                SyntheticStream.event("testEnded", testID),
            ]
        )
        // The runner's root differs from the paths it reports, so only the file IDs are usable.
        let reader = try SwiftTestingStreamReader(version: "6.4", packageRoot: "/elsewhere", locator: streamLocator)
        let reading = try reader.read(SyntheticStream.data(lines))
        let result = try #require(reading.tests.first)
        #expect(result.file == SyntheticStream.file)
        #expect(result.outcome == .fail(site: .assertion))
        #expect(result.cell?.issues.first?.location == IssueLocation(path: SyntheticStream.file, line: 12, column: 9))
        #expect(reading.warnings.isEmpty)
    }

    @Test("E90: a side's locator knows the side's test files by its layout")
    func sideLocator() {
        let entry = InventoryEntry(
            key: Self.key, file: "Tests/T/A.swift", span: LineSpan(start: 10, end: 14),
            framework: "xctest", bodyHash: "h"
        )
        let side = SwiftRevisionAnalysis.Side(
            snapshot: InventorySnapshot(entries: [entry]),
            sources: [],
            package: SwiftPackageSide(
                layout: .conventional, manifest: nil, manifestName: "Package.swift",
                paths: ["Package.swift", "Tests/T/A.swift", "Tests/T/Support/Asserts.swift"]
            )
        )
        #expect(side.locator.site(of: IssueLocation(path: "T/A.swift", line: 12), test: Self.key, file: "T/A.swift")
            == .assertion)
    }
}
