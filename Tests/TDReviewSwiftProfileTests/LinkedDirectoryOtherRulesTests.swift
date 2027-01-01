import Foundation
import TDReviewCore
@testable import TDReviewSwiftProfile
import Testing

/// #48: the rules that read more than the test targets' own files see a linked file once too (D20), and act together.
@Suite("Directory links beside renamed helpers, moved tests and silenced tests (D6, D9, D12, D20, D21, D25)")
struct LinkedDirectoryOtherRulesTests {
    typealias Tree = [String: String]

    /// `K` and `M` are test-support targets; `T` depends on `K`, and `U` on `uses`.
    static func manifest(uses support: String = "K", test: String = "") -> String {
        """
        // swift-tools-version: 6.0
        import PackageDescription
        let package = Package(name: "P", products: [.library(name: "L", targets: ["L"])], targets: [
            .target(name: "L"), .target(name: "K", dependencies: ["L"]), .target(name: "M", dependencies: ["L"]),
            .testTarget(name: "T", dependencies: ["L", "K"]\(test)),
            .testTarget(name: "U", dependencies: ["L", "\(support)"]),
        ])
        """
    }

    /// Classifies the change from one tree to another; `links` are each side's links with their targets.
    static func analyze(
        _ base: Tree, _ head: Tree, links: (base: Tree, head: Tree)
    ) throws -> ClassificationResult {
        let fixture = try PackageRepositoryFixture()
        defer { fixture.remove() }
        func commit(_ tree: Tree, _ links: Tree) throws -> String {
            for (path, text) in tree { try fixture.write(path, text) }
            for (path, target) in links { try fixture.symlink(path, to: target) }
            return try fixture.commit("side")
        }
        let common = ["Package.swift": manifest(), "Sources/L/L.swift": "public let one = 1\n"]
        let baseCommit = try commit(common.merging(base) { $1 }, links.base)
        for path in links.base.keys { try fixture.delete(path) }
        for path in base.keys where head[path] == nil && common[path] == nil { try fixture.delete(path) }
        let headCommit = try commit(head, links.head)
        return try SwiftClassification.classify(
            repository: fixture.repository, base: baseCommit, head: headCommit, packagePrefix: ""
        )
    }

    static func rows(_ result: ClassificationResult) -> [String] {
        result.rows.map { row in
            ([row.key.description, row.changeClass.rawValue] + row.supportCauses.map(\.path)).joined(separator: " ")
        }
        .sorted()
    }

    // MARK: - Another function (D12)

    @Test("A link added or removed beside the helpers doesn't make them look new or gone", arguments: [
        (Tree(), ["Tests/T/Link": "Sub"]), (["Tests/T/Link": "Sub"], Tree()),
        (["Tests/T/Link": "Sub"], ["Tests/T/Link": "Sub"]),
    ])
    func otherFunction(base: Tree, head: Tree) throws {
        func tree(_ helper: String) -> Tree {
            [
                "Tests/T/Sub/H.swift":
                    "func validate(_ n: Int) -> [Int] { [] }\nfunc lint(_ n: Int) -> [Int] { [n] }\n",
                "Tests/T/Main.swift": """
                import Testing
                @Test func main() {
                    let found = \(helper)(1)
                    #expect(found.isEmpty)
                }
                """,
            ]
        }
        let result = try Self.analyze(tree("validate"), tree("lint"), links: (base, head))
        #expect(result.rows.map(\.changeClass) == [.modifiedAssertive])
        #expect(result.rows.first?.direction == .changed)
    }

    @Test("A link beside production's helpers doesn't declare them again")
    func productionHelpers() throws {
        func tree(_ helper: String) -> Tree {
            [
                "Sources/L/Sub/H.swift":
                    "public func validate(_ n: Int) -> [Int] { [] }\npublic func lint(_ n: Int) -> [Int] { [n] }\n",
                "Tests/T/Main.swift": """
                import L
                import Testing
                @Test func main() {
                    let found = \(helper)(1)
                    #expect(found.isEmpty)
                }
                """,
            ]
        }
        let result = try Self.analyze(tree("validate"), tree("lint"), links: ([:], ["Sources/L/Link": "Sub"]))
        #expect(result.rows.map(\.changeClass) == [.modifiedAssertive])
    }

    // MARK: - A moved test (D9)

    private static let calls = """
        import K
        import Testing
        @Suite struct Alpha { @Test func alpha() { #expect(helper() == 1) } }
        """

    @Test("A test that moves while a link to its test-support target's directory appears finds the same helper")
    func movedBesideLink() throws {
        let support = ["Sources/K/Core/K.swift": "public func helper() -> Int { 1 }\n"]
        let result = try Self.analyze(
            support.merging(["Tests/T/A.swift": Self.calls]) { $1 },
            support.merging(["Tests/U/A.swift": Self.calls]) { $1 },
            links: ([:], ["Sources/K/Link": "Core"])
        )
        #expect(Self.rows(result) == ["U.Alpha/alpha() unchanged"])
    }

    @Test("Another test-support target's helper behind a link is named once, by its real path")
    func movedToLinkedHelper() throws {
        let files = [
            "Package.swift": Self.manifest(uses: "M"),
            "Sources/K/Core/K.swift": "public func helper() -> Int { 1 }\n",
            "Sources/M/Core/M.swift": "public func helper() -> Int { 2 }\n",
        ]
        let text = Self.calls.replacingOccurrences(of: "import K", with: "import K\nimport M")
        let links = ["Sources/M/ALink": "Core", "Sources/K/ALink": "Core"]
        let result = try Self.analyze(
            files.merging(["Tests/T/A.swift": text]) { $1 }, files.merging(["Tests/U/A.swift": text]) { $1 },
            links: (links, links)
        )
        #expect(Self.rows(result) == ["U.Alpha/alpha() support-affected Sources/M/Core/M.swift"])
    }

    @Test("A resource that a target compiles by a link is still found by the path it is a resource at")
    func movedToSwiftResource() throws {
        let test = """
            import Testing
            @Suite struct Alpha {
                @Test func alpha() throws {
                    #expect(try load(Bundle.module.url(forResource: "Sample", withExtension: "swift")) == 1)
                }
            }
            """
        let files = [
            "Package.swift": Self.manifest(test: ", resources: [.copy(\"Data\")]")
                .replacingOccurrences(of: "\"L\", \"K\"])", with: "\"L\", \"K\"], resources: [.copy(\"Data\")])"),
            "Tests/T/Data/Sample.swift": "let sample = 1\n", "Tests/U/Data/Sample.swift": "let sample = 2\n",
        ]
        let links = ["Tests/T/Link": "Data", "Tests/U/Link": "Data"]
        let result = try Self.analyze(
            files.merging(["Tests/T/A.swift": test]) { $1 }, files.merging(["Tests/U/A.swift": test]) { $1 },
            links: (links, links)
        )
        #expect(Self.rows(result) == ["U.Alpha/alpha() support-affected Tests/U/Data/Sample.swift"])
    }

    // MARK: - A silenced test (D6, D21)

    private static func suite(_ declaration: String, imports: String = "K") -> String {
        """
        import XCTest
        import \(imports)
        \(declaration) { func testTotal() { XCTAssertEqual(helper(), 3) } }
        """
    }

    @Test("A class behind a link whose superclass, behind another, stops being an XCTestCase is silenced once")
    func plainSuperclass() throws {
        let test = ["Tests/T/Sub/ATests.swift": Self.suite("final class ATests: Fixture")]
        let file = "Sources/K/Core/Fixture.swift"
        let links = ["Tests/T/Link": "Sub", "Sources/K/Link": "Core"]
        let result = try Self.analyze(
            test.merging([file: "import XCTest\nopen class Fixture: XCTestCase {}\n"]) { $1 },
            test.merging([file: "open class Fixture {}\n"]) { $1 },
            links: (links, links)
        )
        #expect(result.rows.map(\.key.description) == ["T.ATests/testTotal"])
        #expect(result.rows.map(\.changeClass) == [.silenced])
        #expect(result.rows.map(\.file) == ["Tests/T/Sub/ATests.swift"])
    }

    @Test("A file that leaves its target and is linked back in still runs, so it silences no test")
    func movedOutAndLinkedIn() throws {
        // `testCopy` is deleted, and the test that stays has its body.
        func text(_ more: String) -> String {
            """
            import XCTest
            final class ATests: XCTestCase {
                func testTotal() { XCTAssertEqual(total(), 3) }
                \(more)
            }
            """
        }
        let base = ["Tests/T/Sub/ATests.swift": text("func testCopy() { XCTAssertEqual(total(), 3) }")]
        let head = ["Shared/ATests.swift": text("")]
        let linked = try Self.analyze(base, head, links: ([:], ["Tests/T/Link": "../../Shared"]))
        #expect(linked.rows.map { "\($0.key.description) \($0.changeClass.rawValue)" }.sorted()
            == ["T.ATests/testCopy dropped", "T.ATests/testTotal unchanged"])
        let moved = try Self.analyze(base, head, links: ([:], [:]))
        #expect(moved.rows.first { $0.key.name == "testTotal" }?.changeClass == .silenced)
    }

    @Test("A test moves to a target with another superclass of its name: another helper, or no XCTestCase", arguments: [
        ("import XCTest\nopen class Fixture: XCTestCase { public func helper() -> Int { 4 } }\n",
         "U.ATests/testTotal support-affected Sources/M/Fixture.swift"),
        ("import XCTest\nopen class Fixture: XCTestCase { public func helper() -> Int { 3 } }\n",
         "U.ATests/testTotal unchanged"),
        ("open class Fixture { public func helper() -> Int { 3 } }\n", "T.ATests/testTotal silenced"),
    ])
    func movedWithSuperclass(fixture: String, row: String) throws {
        let files = [
            "Package.swift": Self.manifest(uses: "M"),
            "Sources/K/Fixture.swift":
                "import XCTest\nopen class Fixture: XCTestCase { public func helper() -> Int { 3 } }\n",
            "Sources/M/Fixture.swift": fixture,
        ]
        let result = try Self.analyze(
            files.merging(["Tests/T/A.swift": Self.suite("final class ATests: Fixture")]) { $1 },
            files.merging(["Tests/U/A.swift": Self.suite("final class ATests: Fixture", imports: "M")]) { $1 },
            links: ([:], [:])
        )
        #expect(Self.rows(result) == [row])
    }

    // MARK: - A manifest that is not static (D25)

    private static func dynamic(_ exclude: String) -> String {
        """
        // swift-tools-version: 6.0
        import PackageDescription
        let targets: [Target] = [.target(name: "L"), .testTarget(name: "T"\(exclude))]
        let package = Package(name: "P", targets: targets)
        """
    }

    @Test("A file that a literal exclude: takes out at one path only is listed at the other, not as left out")
    func literalExclude() throws {
        let test = ["Tests/T/Sub/ATests.swift": Self.suite("final class ATests: XCTestCase")]
        func change(_ exclude: String) throws -> ClassificationResult {
            let links = ["Tests/T/Link": "Sub"]
            return try Self.analyze(
                test.merging(["Package.swift": Self.dynamic("")]) { $1 },
                test.merging(["Package.swift": Self.dynamic(exclude)]) { $1 },
                links: (links, links)
            )
        }
        let one = try change(", exclude: [\"Sub\"]")
        #expect(one.rows.map(\.file) == ["Tests/T/Link/ATests.swift"])
        #expect(one.rows.map(\.changeClass) == [.supportAffected])
        #expect(one.disclosures.allSatisfy { !$0.contains("not inventoried") })
        let both = try change(", exclude: [\"Sub\", \"Link\"]")
        #expect(both.rows.map(\.changeClass) == [.silenced])
        #expect(both.disclosures.contains { $0.contains("not inventoried") })
    }

    // MARK: - One reader

    @Test("A text is read once, whichever check asks, and one that is not UTF-8 is left out each time")
    func readsOnce() throws {
        let fixture = try PackageRepositoryFixture()
        try fixture.write("a.swift", "let a = 1\n")
        try fixture.write("b.swift", Data([0x2F, 0x2F, 0x20, 0xE9, 0x0A]))
        let blobs = try fixture.repository.blobs(at: try fixture.commit("files"), under: "")
        let texts = BlobTexts(fixture.repository)
        let shas = Array(blobs.values)
        let first = try texts.texts(of: shas)
        #expect(first == [blobs["a.swift"] ?? "": "let a = 1\n"])
        // With the repository gone, another read of it would throw.
        fixture.remove()
        #expect(try texts.texts(of: shas) == first)
    }
}
