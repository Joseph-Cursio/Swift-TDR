import Foundation
import TDReviewCore
import Testing

/// ID-3, SW-5, E119 on real packages: a test target whose name is not a Swift identifier, one named with a letter
/// C99 lacks (#35), and tests declared in both branches of an `#if`. Each builds and runs four arms, so they run only
/// with `TD_REVIEW_E2E=1`.
@Suite(
    "td-review pr joins results to rows end to end (TD_REVIEW_E2E=1)",
    .enabled(if: ProcessInfo.processInfo.environment["TD_REVIEW_E2E"] == "1"),
    .serialized
)
struct ResultJoinEndToEndTests {
    static let manifest = """
        // swift-tools-version: 6.0
        import PackageDescription
        let package = Package(name: "Join", targets: [
            .target(name: "My-Lib"),
            .testTarget(name: "My-LibTests", dependencies: ["My-Lib"]),
            .testTarget(name: "TwinTests", dependencies: ["My-Lib"]),
        ])
        """

    /// `limit` is what the tests edited at head compare with.
    static func hyphen(limit: Int) -> String {
        """
        import My_Lib
        import Testing
        import XCTest

        func check(_ ok: Bool, file: StaticString = #file, line: UInt = #line) {
            XCTAssertTrue(ok, file: file, line: line)
        }
        final class HyphenXCTests: XCTestCase {
            func testHelper() { check(answer() == 1) }
            func testEdited() { XCTAssertGreaterThan(answer(), \(limit)) }
        }
        @Suite struct HyphenSwiftTests {
            @Test func one() { #expect(answer() == 1) }
            @Test func edited() { #expect(answer() > \(limit)) }
        }
        """
    }

    static func twins(limit: Int) -> String {
        """
        import My_Lib
        import Testing
        import XCTest

        final class TwinXCTests: XCTestCase {
            #if swift(>=3)
            func testTwin() { XCTAssertGreaterThan(answer(), 0) }
            #else
            func testTwin() { XCTFail("not compiled") }
            #endif
        }
        #if swift(>=3)
        @Test func twin() { #expect(answer() > 0) }
        #else
        @Test func twin() { #expect(Bool(false)) }
        #endif
        @Suite struct Overloads {
            @Test(arguments: [1]) func over(_ value: Int) { #expect(answer() > \(limit)) }
            @Test(arguments: ["a"]) func over(_ value: String) { #expect(answer() == 1) }
        }
        """
    }

    static func labels(_ row: [String: Any]) -> [String] {
        let cells = row["cells"] as? [String: [String: Any]] ?? [:]
        return Arm.allCases.map { cells[$0.rawValue]?["label"] as? String ?? "?" }
    }

    static func report(
        _ fixture: GitFixture, base: String, head: String
    ) throws -> (stdout: String, rows: [[String: Any]]) {
        let run = try CLIRun.tdReview([
            "pr", "--provenance", "--package-path", fixture.root.path,
            "--base", base, "--head", head, "--format", "json",
        ])
        let json = try #require(
            try JSONSerialization.jsonObject(with: Data(run.stdout.utf8)) as? [String: Any], "\(run.stderr)"
        )
        return (run.stdout, try #require(json["rows"] as? [[String: Any]]))
    }

    static func cells(_ name: String, in rows: [[String: Any]]) -> [[String]] {
        rows.filter { ($0["id"] as? [String: Any])?["name"] as? String == name }.map(labels)
    }

    /// What ``hyphen(limit:)``'s tests read when `answer()` and the limit go up together.
    static func expectHyphenCells(_ rows: [[String: Any]]) {
        for name in ["testHelper", "one()"] {
            #expect(cells(name, in: rows) == [["PASS", "·", "·", "FAIL@A"]], "\(name)")
        }
        for name in ["testEdited", "edited()"] {
            #expect(cells(name, in: rows) == [["PASS", "FAIL@A", "PASS", "PASS"]], "\(name)")
        }
    }

    /// SwiftPM builds `ẞTests` as the module `_Tests` (#35).
    @Test("Every result reaches its row when the target is named with a letter C99 lacks")
    func letterOutsideC99() throws {
        let fixture = try GitFixture()
        defer { fixture.remove() }
        try fixture.write("Package.swift", """
            // swift-tools-version: 6.0
            import PackageDescription
            let package = Package(name: "Letter", targets: [
                .target(name: "My-Lib"),
                .testTarget(name: "\u{1E9E}Tests", dependencies: ["My-Lib"]),
            ])
            """)
        try fixture.write("Sources/My-Lib/Lib.swift", "public func answer() -> Int { 1 }\n")
        try fixture.write("Tests/\u{1E9E}Tests/Hyphen.swift", Self.hyphen(limit: 0))
        let base = try fixture.commit("base")
        try fixture.write("Sources/My-Lib/Lib.swift", "public func answer() -> Int { 2 }\n")
        try fixture.write("Tests/\u{1E9E}Tests/Hyphen.swift", Self.hyphen(limit: 1))
        let head = try fixture.commit("head")
        let rows = try Self.report(fixture, base: base, head: head).rows
        Self.expectHyphenCells(rows)
        #expect(Set(rows.compactMap { ($0["id"] as? [String: Any])?["module"] as? String }) == ["\u{1E9E}Tests"])
    }

    @Test("Every result reaches its own row: the hyphenated target's in four arms, and each twin's")
    func join() throws {
        let fixture = try GitFixture()
        defer { fixture.remove() }
        try fixture.write("Package.swift", Self.manifest)
        try fixture.write("Sources/My-Lib/Lib.swift", "public func answer() -> Int { 1 }\n")
        try fixture.write("Tests/My-LibTests/Hyphen.swift", Self.hyphen(limit: 0))
        try fixture.write("Tests/TwinTests/Twin.swift", Self.twins(limit: 0))
        let base = try fixture.commit("base")
        try fixture.write("Sources/My-Lib/Lib.swift", "public func answer() -> Int { 2 }\n")
        try fixture.write("Tests/My-LibTests/Hyphen.swift", Self.hyphen(limit: 1))
        try fixture.write("Tests/TwinTests/Twin.swift", Self.twins(limit: 1))
        let head = try fixture.commit("head")
        let (stdout, rows) = try Self.report(fixture, base: base, head: head)
        func cells(_ name: String) -> [[String]] { Self.cells(name, in: rows) }
        Self.expectHyphenCells(rows)
        #expect(cells("twin()") == [["PASS", "·", "·", "PASS"], ["NOT-RUN", "·", "·", "NOT-RUN"]])
        #expect(cells("testTwin") == [["INFRA", "·", "·", "INFRA"], ["INFRA", "·", "·", "INFRA"]])
        // The edited overload is Dropped and New (ID-3); the other, Unchanged, is the regression.
        #expect(cells("over(_:)").contains(["PASS", "·", "·", "FAIL@A"]), "\(cells("over(_:)"))")
        #expect(!stdout.contains("no inventory entry"))
        // Both twins of `twin()` are Unchanged, and only the first one's body names the changed function (#34).
        let links = rows.filter { ($0["id"] as? [String: Any])?["name"] as? String == "twin()" }
            .map { (($0["verdict"] as? [String: Any])?["links"] as? [Any])?.count }
        #expect(links == [1, 0])
    }
}
