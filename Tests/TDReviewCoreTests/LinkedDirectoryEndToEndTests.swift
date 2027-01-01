import Foundation
import TDReviewCore
import Testing

/// D20, E90 on a real package: tests in directories the target also reaches by a link, whose path the runner and
/// the compiler report as the file system pleases. It builds and runs four arms, so it runs only with
/// `TD_REVIEW_E2E=1`.
@Suite(
    "td-review pr reads tests in linked directories end to end (TD_REVIEW_E2E=1)",
    .enabled(if: ProcessInfo.processInfo.environment["TD_REVIEW_E2E"] == "1")
)
struct LinkedDirectoryEndToEndTests {
    /// Real directories with their links. SwiftPM compiles each under the one listed last, which depends on the names:
    /// on APFS `Q1` and `zz` are compiled under their own paths, `Sub` and `Mid` under their links'.
    static let directories = ["Sub": "Link", "Mid": "ZLink", "Q1": "ALink", "zz": "Fix_tures"]

    static let manifest = """
        // swift-tools-version: 6.0
        import PackageDescription
        let package = Package(name: "Linked", targets: [
            .target(name: "Lib"),
            .testTarget(name: "LinkTests", dependencies: ["Lib"]),
        ])
        """

    /// `limit` is what the tests edited at head compare with.
    static func tests(_ name: String, limit: Int) -> String {
        """
        import Lib
        import Testing
        import XCTest

        private func check(_ ok: Bool, file: StaticString = #file, line: UInt = #line) {
            XCTAssertTrue(ok, file: file, line: line)
        }
        final class \(name)XCTests: XCTestCase {
            func testHolds() { XCTAssertEqual(answer(), 1) }
            func testHelper() { check(answer() == 1) }
            func testEdited() { XCTAssertGreaterThan(answer(), \(limit)) }
        }
        @Suite struct \(name)SwiftTests {
            @Test func holds() { #expect(answer() == 1) }
            @Test func edited() { #expect(answer() > \(limit)) }
        }
        """
    }

    static func location(of row: [String: Any], in arm: Arm) -> String? {
        let cell = (row["cells"] as? [String: [String: Any]])?[arm.rawValue]
        let issue = (cell?["issues"] as? [[String: Any]])?.first
        return (issue?["location"] as? [String: Any])?["path"] as? String
    }

    @Test("Each test in a linked directory has one row, its results and its file's own path in every arm")
    func linkedDirectories() throws {
        let fixture = try GitFixture()
        defer { fixture.remove() }
        try fixture.write("Package.swift", Self.manifest)
        try fixture.write("Sources/Lib/Lib.swift", "public func answer() -> Int { 1 }\n")
        for (directory, link) in Self.directories {
            try fixture.write("Tests/LinkTests/\(directory)/\(directory).swift", Self.tests(directory, limit: 0))
            try fixture.symlink("Tests/LinkTests/\(link)", to: directory)
        }
        let base = try fixture.commit("base")
        try fixture.write("Sources/Lib/Lib.swift", """
            public func answer() -> Int { 2 }
            public func fresh() -> Int { 3 }
            """)
        for directory in Self.directories.keys {
            try fixture.write("Tests/LinkTests/\(directory)/\(directory).swift", Self.tests(directory, limit: 1))
            try fixture.write("Tests/LinkTests/\(directory)/\(directory)New.swift", """
                import Lib
                import Testing
                @Test func new\(directory)() { #expect(fresh() == 3) }
                """)
        }
        let head = try fixture.commit("head")
        let (stdout, rows) = try ResultJoinEndToEndTests.report(fixture, base: base, head: head)

        #expect(rows.count == 6 * Self.directories.count)
        for directory in Self.directories.keys {
            let file = "Tests/LinkTests/\(directory)/\(directory).swift"
            let added = "Tests/LinkTests/\(directory)/\(directory)New.swift"
            func row(_ name: String, in file: String) throws -> [String: Any] {
                try #require(rows.first { row in
                    row["file"] as? String == file && (row["id"] as? [String: Any])?["name"] as? String == name
                }, "\(name) in \(file)")
            }
            for name in ["testHolds", "testHelper", "holds()"] {
                let found = try row(name, in: file)
                #expect(ResultJoinEndToEndTests.labels(found) == ["PASS", "·", "·", "FAIL@A"], "\(name) in \(file)")
                #expect(Self.location(of: found, in: .r11) == file, "\(name)")
            }
            for name in ["testEdited", "edited()"] {
                let found = try row(name, in: file)
                #expect(ResultJoinEndToEndTests.labels(found) == ["PASS", "FAIL@A", "PASS", "PASS"], "\(name), \(file)")
                #expect(Self.location(of: found, in: .r01) == file, "\(name)")
            }
            let new = try row("new\(directory)()", in: added)
            #expect(ResultJoinEndToEndTests.labels(new) == ["—", "DNC(unit)", "—", "PASS"], "\(added)")
            #expect(Self.location(of: new, in: .r01) == added)
        }
        #expect(!stdout.contains("no inventory entry"))
        for link in Self.directories.values {
            #expect(!stdout.contains("LinkTests/\(link)/"))
        }
    }
}
