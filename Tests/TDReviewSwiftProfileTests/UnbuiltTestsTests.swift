import TDReviewCore
@testable import TDReviewSwiftProfile
import Testing

/// D6: a test whose class is no longer an XCTest class, or whose file its target leaves out now, is
/// Silenced (`no-longer-discoverable`), not Dropped, and changes nothing for the target's other tests (D9).
@Suite("Tests lost with their class or their file (D6)")
struct UnbuiltTestsTests {
    private static let path = "Tests/LibTests/ATests.swift"
    private static let marker = ["no-longer-discoverable"]

    private static func xctest(_ declaration: String, members: String = "") -> String {
        """
        import XCTest
        \(declaration) {
            func testTotal() { XCTAssertEqual(total(), 3) }
            \(members)
        }
        """
    }

    private static func manifest(_ testTargets: String) -> String {
        """
        // swift-tools-version: 6.0
        import PackageDescription
        let package = Package(
            name: "Lib", products: [.library(name: "Lib", targets: ["Lib"])],
            targets: [.target(name: "Lib")\(testTargets)]
        )
        """
    }

    private static func testTarget(excluding paths: String = "") -> String {
        ", .testTarget(name: \"LibTests\", dependencies: [\"Lib\"], exclude: [\(paths)])"
    }

    // MARK: - The class

    @Test(
        "A class that stops being an XCTestCase silences its tests",
        arguments: [
            "final class ATests", "struct ATests", "final class ATests: Sendable", "final class ATests: NSObject",
            "class Plain {}\nfinal class ATests: Plain",
        ]
    )
    func superclassLost(head: String) throws {
        let result = RevisionPairFixture.classifyFile(
            Self.path, base: Self.xctest("final class ATests: XCTestCase"), head: Self.xctest(head)
        )
        let row = try RevisionPairFixture.row("LibTests.ATests/testTotal", in: result)
        #expect(row.changeClass == .silenced)
        #expect(row.silenceMarkers == Self.marker)
        #expect(row.headKey == nil)
    }

    @Test(
        "A class whose new superclass is, or may be, an XCTestCase keeps its tests (D21)",
        arguments: ["class Shared: XCTestCase {}\nfinal class ATests: Shared", "final class ATests: SharedElsewhere"]
    )
    func superclassStillATestCase(head: String) throws {
        let result = RevisionPairFixture.classifyFile(
            Self.path, base: Self.xctest("final class ATests: XCTestCase"), head: Self.xctest(head)
        )
        #expect(try RevisionPairFixture.row("LibTests.ATests/testTotal", in: result).headKey != nil)
    }

    @Test(
        "A base class that is another class on one platform only is still an XCTest class (D21)",
        arguments: [
            "#if os(watchOS)\nclass Shared: NSObject {}\n#else\nclass Shared: XCTestCase {}\n#endif",
            "#if os(watchOS)\ntypealias Shared = NSObject\n#else\ntypealias Shared = XCTestCase\n#endif",
            "#if !os(watchOS)\ntypealias Shared = XCTestCase\n#else\ntypealias Shared = NSObject\n#endif",
            "class Shim {}\n#if os(Linux)\nclass Shared: Shim {}\n#else\nclass Shared: XCTestCase {}\n#endif",
            "class Shim {}\n#if !os(Linux)\ntypealias Shared = XCTestCase\n#else\ntypealias Shared = Shim\n#endif",
        ]
    )
    func platformTwins(shared: String) throws {
        let source = Self.xctest("\(shared)\nfinal class ATests: Shared")
        let result = RevisionPairFixture.classifyFile(Self.path, base: source, head: source)
        #expect(try RevisionPairFixture.row("LibTests.ATests/testTotal", in: result).changeClass == .unchanged)
    }

    @Test("A long chain of classes is followed once, and one that names itself ends")
    func chains() throws {
        let chain = (1..<40).map { "class C\($0): C\($0 - 1) {}" }.joined(separator: "\n")
        let deep = Self.xctest("class C0: XCTestCase {}\n\(chain)\nfinal class ATests: C39")
        #expect(RevisionPairFixture.classifyFile(Self.path, base: deep, head: deep).rows.count == 1)
        // Twins at every level: looked into again for each, this would not end.
        let levels = (1..<60).map { level in
            "#if DEBUG\nclass C\(level): C\(level - 1) {}\n#else\nclass C\(level): Plain\(level) {}\n#endif\n"
                + "class Plain\(level): C\(level - 1) {}"
        }
        let twinned = Self.xctest(
            "class C0: XCTestCase {}\n\(levels.joined(separator: "\n"))\nfinal class ATests: C59"
        )
        #expect(RevisionPairFixture.classifyFile(Self.path, base: twinned, head: twinned).rows.count == 1)
        let twins = "class A: B {}\nclass B: A {}\nclass A: B {}\nclass B: A {}"
        let circular = Self.xctest("\(twins)\nfinal class ATests: A")
        #expect(RevisionPairFixture.classifyFile(Self.path, base: circular, head: circular).rows.isEmpty)
    }

    @Test("A base class that stops being an XCTestCase silences its subclasses' tests, inherited ones too (SW-7)")
    func ancestorLost() {
        let subclass = "\nfinal class SubTests: ATests { func testMore() { XCTAssertEqual(total(), 4) } }"
        let result = RevisionPairFixture.classifyFile(
            Self.path,
            base: Self.xctest("class ATests: XCTestCase") + subclass, head: Self.xctest("class ATests") + subclass
        )
        #expect(result.rows.map(\.key.description) == [
            "LibTests.ATests/testTotal", "LibTests.SubTests/testMore", "LibTests.SubTests/testTotal",
        ])
        #expect(result.rows.allSatisfy { $0.silenceMarkers == Self.marker })
    }

    @Test("A test deleted from a class that also stops being an XCTestCase is Dropped")
    func deletedWithTheSuperclass() throws {
        let result = RevisionPairFixture.classifyFile(
            Self.path,
            base: Self.xctest("class ATests: XCTestCase", members: "func testGone() { XCTAssertTrue(isOpen()) }"),
            head: Self.xctest("class ATests")
        )
        #expect(try RevisionPairFixture.row("LibTests.ATests/testGone", in: result).changeClass == .dropped)
        #expect(try RevisionPairFixture.row("LibTests.ATests/testTotal", in: result).changeClass == .silenced)
    }

    @Test("A helper the class had at base is no evidence for a deleted test")
    func helperIsNoEvidence() throws {
        let helper = "func total() -> Int { 3 }"
        let result = RevisionPairFixture.classifyFile(
            Self.path,
            base: Self.xctest("class ATests: XCTestCase", members: helper),
            head: "class ATests { \(helper) }"
        )
        #expect(try RevisionPairFixture.row("LibTests.ATests/testTotal", in: result).changeClass == .dropped)
    }

    @Test("A suite rewritten for Swift Testing reads Dropped and New, as before")
    func migrated() throws {
        let result = RevisionPairFixture.classifyFile(
            Self.path,
            base: Self.xctest("final class ATests: XCTestCase"),
            head: "import Testing\nstruct ATests { @Test func testTotal() { #expect(total() == 3) } }"
        )
        #expect(try RevisionPairFixture.row("LibTests.ATests/testTotal", in: result).changeClass == .dropped)
        #expect(try RevisionPairFixture.row("LibTests.ATests/testTotal()", in: result).changeClass == .new)
    }

    // MARK: - The file

    /// `classify` on two commits; `base` and `head` are `[path: contents]`, whole trees.
    private static func classify(base: [String: String], head: [String: String]) throws -> [String: ChangeClass] {
        let fixture = try PackageRepositoryFixture()
        defer { fixture.remove() }
        for (file, text) in base { try fixture.write(file, text) }
        let baseCommit = try fixture.commit("base")
        for file in base.keys where head[file] == nil { try fixture.delete(file) }
        for (file, text) in head { try fixture.write(file, text) }
        let result = try SwiftClassification.classify(
            repository: fixture.repository, base: baseCommit, head: try fixture.commit("head"), packagePrefix: ""
        )
        return Dictionary(uniqueKeysWithValues: result.rows.map { ($0.key.description, $0.changeClass) })
    }

    private static let test = xctest("final class ATests: XCTestCase")

    @Test("A file the manifest excludes, moved or not, silences its tests")
    func fileLeftOut() throws {
        let base = ["Package.swift": Self.manifest(Self.testTarget()), Self.path: Self.test]
        let heads = [
            ["Package.swift": Self.manifest(Self.testTarget(excluding: "\"ATests.swift\"")), Self.path: Self.test],
            [
                "Package.swift": Self.manifest(Self.testTarget(excluding: "\"Off\"")),
                "Tests/LibTests/Off/ATests.swift": Self.test,
            ],
        ]
        for head in heads {
            #expect(try Self.classify(base: base, head: head) == ["LibTests.ATests/testTotal": .silenced])
        }
    }

    @Test("A test whose target is gone from the manifest is Dropped, though its file is still there")
    func targetGone() throws {
        let base = ["Package.swift": Self.manifest(Self.testTarget()), Self.path: Self.test]
        let head = ["Package.swift": Self.manifest(""), Self.path: Self.test]
        #expect(try Self.classify(base: base, head: head) == ["LibTests.ATests/testTotal": .dropped])
    }

    @Test("A copy in a file that was excluded all along says nothing about a deleted test")
    func alwaysExcluded() throws {
        let copy = ["Tests/LibTests/Old/ATests.swift": Self.test]
        let manifest = ["Package.swift": Self.manifest(Self.testTarget(excluding: "\"Old\""))]
        let head = copy.merging(manifest) { $1 }
        let base = head.merging([Self.path: Self.test]) { $1 }
        #expect(try Self.classify(base: base, head: head) == ["LibTests.ATests/testTotal": .dropped])
    }

    @Test("The helpers of an excluded file mark none of the target's other tests (D9)")
    func supportUnaffected() throws {
        let other = SourceFile(path: "Tests/LibTests/BTests.swift", contents: Self.xctest("class BTests: XCTestCase"))
        let lost = SourceFile(path: Self.path, contents: Self.xctest(
            "final class ATests: XCTestCase", members: "func helper() {}"
        ) + "\nprivate func three() -> Int { 3 }")
        func layout(excluding paths: String) -> SwiftPackageLayout {
            .parse(manifest: Self.manifest(Self.testTarget(excluding: paths)), paths: [other.path, lost.path])
        }
        let snapshots = SwiftTestInventory.snapshots(
            base: [other, lost], baseLayout: layout(excluding: ""),
            head: [other], headLayout: layout(excluding: "\"ATests.swift\""), unbuiltHead: [lost]
        )
        #expect(snapshots.head.entries.map(\.file) == [other.path])
        let result = ChangeClassifier(comparator: SwiftBodyComparator()).classify(
            base: snapshots.base, head: snapshots.head, changedPaths: []
        )
        #expect(result.rows.map(\.changeClass) == [.silenced, .unchanged])
    }
}
