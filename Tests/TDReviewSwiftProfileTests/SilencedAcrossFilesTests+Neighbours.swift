import Foundation
import TDReviewCore
import TDReviewSwiftProfile
import Testing

/// The ordinary neighbours of those cases (#48): a test that still runs, or was deleted, next to a file, a type or a
/// target that only looks like the cause.
extension SilencedAcrossFilesTests {
    // MARK: - Targets that share files (D25)

    /// A manifest that is not static, with `statements` after its `targets` variable.
    private static func dynamicManifest(_ targets: String, then statements: String = "") -> Tree {
        let text = """
            // swift-tools-version: 6.0
            import PackageDescription
            var targets: [Target] = [.target(name: "Lib"), \(targets)]
            \(statements)
            let package = Package(name: "Lib", targets: targets)
            """
        return ["Package.swift": text]
    }

    private static func testClass(_ name: String, total: Int = 3) -> String {
        "import XCTest\nfinal class \(name): XCTestCase { func testIt() { XCTAssertEqual(total(), \(total)) } }"
    }

    @Test(
        "A file that one target excludes and another with the same directory may build is still a test file",
        arguments: [
            dynamicManifest(
                ".testTarget(name: \"AT\", path: \"Tests\", exclude: [\"B.swift\"]), "
                    + ".testTarget(name: \"BT\", path: \"Tests\", exclude: [\"A.swift\"])"
            ),
            dynamicManifest("", then: """
                #if os(Linux)
                targets.append(.testTarget(name: "AT", path: "Tests", exclude: ["B.swift"]))
                #else
                targets.append(.testTarget(name: "BT", path: "Tests"))
                #endif
                """),
        ]
    )
    func sharedDirectory(manifest: Tree) throws {
        let tests = ["Tests/A.swift": Self.testClass("A"), "Tests/B.swift": Self.testClass("B")]
        let files = manifest.merging(tests) { $1 }
        let edited = files.merging(["Tests/B.swift": Self.testClass("B", total: 4)]) { $1 }
        #expect(try Self.classes(base: files, head: edited)
            == ["AT.A/testIt": .unchanged, "AT.B/testIt": .modifiedAssertive])
        let whole = files.merging(Self.dynamicManifest(".testTarget(name: \"AT\", path: \"Tests\")")) { $1 }
        #expect(try Self.classes(base: whole, head: files)
            == ["AT.A/testIt": .supportAffected, "AT.B/testIt": .supportAffected])
    }

    // MARK: - A type the naming file can't see (D21)

    @Test(
        "A plain import sees public, open and package declarations of the superclass only",
        arguments: [
            ("class Fixture {}", ChangeClass.supportAffected), ("internal struct Fixture {}", .supportAffected),
            ("protocol Fixture {}", .supportAffected), ("private protocol Fixture {}", .supportAffected),
            ("typealias Fixture = Plain\nopen class Plain {}", .supportAffected),
            ("package class Fixture {}", .silenced),
        ]
    )
    func visibleSuperclass(support: String, expected: ChangeClass) throws {
        let files = ["Sources/Support/Fixture.swift": support]
        #expect(try Self.superclassChange(files, imports: "ExtTesting\nimport Support") == expected)
    }

    @Test(
        "A nested type is seen when its extension or its own modifier, and the type around it, are public",
        arguments: [
            ("public enum Cases {}\npublic extension Cases { class Fixture {} }", ChangeClass.silenced),
            ("public enum Cases {}\nextension Cases { open class Fixture {} }", .silenced),
            ("public enum Cases {}\nextension Cases { class Fixture {} }", .supportAffected),
            ("public enum Cases {}\npublic extension Cases { internal class Fixture {} }", .supportAffected),
            ("public enum Cases { class Fixture {} }", .supportAffected),
            ("enum Cases { public class Fixture {} }", .supportAffected),
        ]
    )
    func visibleNestedSuperclass(support: String, expected: ChangeClass) throws {
        let files = ["Sources/Support/Fixture.swift": support]
        #expect(try Self.superclassChange(files, name: "Cases.Fixture") == expected)
    }

    @Test("@testable sees internal declarations, and no private ones")
    func testableSuperclass() throws {
        let testable = "XCTest\n@testable import Support"
        let cases = [
            ("class Fixture {}", testable, ChangeClass.silenced),
            ("private class Fixture {}", testable, .supportAffected),
            // One of two `#if` branches may not see it.
            ("class Fixture {}", "XCTest\n#if DEBUG\n@testable import Support\n#else\nimport Support\n#endif",
             .supportAffected),
        ]
        for (support, imports, expected) in cases {
            let files = ["Sources/Support/Fixture.swift": support]
            #expect(try Self.superclassChange(files, imports: imports) == expected)
        }
    }

    @Test("A test class keeps its tests when an internal type of an imported target has its superclass's name")
    func internalNamesake() throws {
        let tests = [Self.path: Self.suite("final class ATests: Fixture", imports: "ExtTesting\nimport Support")]
        let file = "Sources/Support/Fixture.swift"
        let classes = try Self.classes(
            base: tests.merging([file: "struct Fixture { var count = 1 }"]) { $1 },
            head: tests.merging([file: "struct Fixture { var count = 2 }"]) { $1 }
        )
        #expect(classes.keys.contains(Self.test))
    }

    @Test("A scoped import that may be what names the superclass, or hide a target's type, settles nothing")
    func scopedImport() throws {
        let support = ["Sources/Support/Fixture.swift": "public class Fixture {}\npublic func total() {}"]
        for (imports, expected) in [
            ("Support\nimport class ExtTesting.Fixture", ChangeClass.supportAffected),
            ("func Support.total\nimport ExtTesting", .supportAffected),
            // One of another name, from a module that declares no such type.
            ("Support\nimport struct Foundation.URL\nimport func Lib.total", .silenced),
        ] {
            #expect(try Self.superclassChange(support, imports: imports) == expected)
        }
        let nested = ["Sources/Support/Fixture.swift": "public enum Cases { public class Fixture {} }"]
        #expect(try Self.superclassChange(
            nested, imports: "Support\nimport enum ExtTesting.Cases", name: "Cases.Fixture"
        ) == .supportAffected)
    }

    // MARK: - A class whose superclass changed elsewhere (D9, D21)

    @Test("A superclass edited in its own target makes no unchanged test file a cause for the other tests")
    func unchangedFileIsNoCause() throws {
        let plain = "open class Fixture { public init() {} }"
        let testCase = "import XCTest\nopen class Fixture: XCTestCase {}"
        let other = "LibTests.CTests/testIt"
        let file = "Sources/Support/Fixture.swift"
        let helper = "extension ATests { func helper() {} }"
        let tests = [
            Self.path: Self.suite("final class ATests: Fixture", more: helper),
            "Tests/LibTests/CTests.swift": Self.testClass("CTests"),
        ]
        // Support is production here, and only the test target's in the other manifest (SW-10).
        for (products, expected) in [("\"Lib\", \"Support\"", ChangeClass.unchanged), ("\"Lib\"", .supportAffected)] {
            let files = tests.merging(["Package.swift": Self.manifest(products: products)]) { $1 }
            let before = files.merging([file: testCase]) { $1 }
            let after = files.merging([file: plain]) { $1 }
            for (base, head, own) in [(before, after, ChangeClass.silenced), (after, before, .new)] {
                let result = try Self.result(base: base, head: head)
                let classes = Dictionary(uniqueKeysWithValues: result.rows.map { ($0.key.description, $0.changeClass) })
                #expect(classes == [Self.test: own, other: expected])
                #expect(!String(describing: result.rows).contains("path: \"\(Self.path)\""))
            }
        }
    }

    @Test("Nor is it one for a test that names the class, or what the class's tests call")
    func unchangedClassIsReachedAlike() throws {
        let file = "Sources/Support/Fixture.swift"
        let names = Self.testClass("CTests").replacingOccurrences(of: "total(), 3", with: "ATests.limit, 3")
        let tests = [
            "Package.swift": Self.manifest(products: "\"Lib\", \"Support\""),
            Self.path: Self.suite("final class ATests: Fixture", more: "extension ATests { static let limit = 3 }")
                .replacingOccurrences(of: "total()", with: "helped()"),
            "Tests/LibTests/Helper.swift": "func helped() -> Int { 3 }",
            "Tests/LibTests/CTests.swift": names,
        ]
        let before = tests.merging([file: "import XCTest\nopen class Fixture: XCTestCase {}"]) { $1 }
        let after = tests.merging([file: "open class Fixture {}"]) { $1 }
        let other = "LibTests.CTests/testIt"
        #expect(try Self.classes(base: before, head: after) == [Self.test: .silenced, other: .unchanged])
        #expect(try Self.classes(base: after, head: before) == [Self.test: .new, other: .unchanged])
        // An edit to what it names still counts.
        let edited = after.merging([
            Self.path: (after[Self.path] ?? "").replacingOccurrences(of: "limit = 3", with: "limit = 4"),
        ]) { $1 }
        #expect(try Self.classes(base: before, head: edited)[other] == .supportAffected)
    }

    // MARK: - Another file with a deleted one's name (D6)

    @Test("A deleted test is dropped when a file with its file's name elsewhere is another one")
    func sameFileName() throws {
        let example = "Example/ExampleTests/ATests.swift"
        let edited = Self.suite("final class ATests: XCTestCase").replacingOccurrences(of: "3)", with: "4)")
        // Added, or there already with a test of the same name that only head has with this body.
        #expect(try Self.classes(base: Self.xctest, head: [example: edited]) == [Self.removed: .dropped])
        let old = edited.replacingOccurrences(of: "4)", with: "5)")
        for text in [edited, Self.xctest[Self.path] ?? "", (Self.xctest[Self.path] ?? "") + "\n// Later.\n"] {
            #expect(try Self.classes(base: Self.xctest.merging([example: old]) { $1 }, head: [example: text])
                == [Self.removed: .dropped])
        }
        // A copy of an empty test says nothing.
        let empty = Self.suite("final class ATests: XCTestCase")
            .replacingOccurrences(of: "XCTAssertEqual(total(), 3)", with: "")
        #expect(try Self.classes(base: [Self.path: empty], head: [example: empty + "\n// Another.\n"])
            == [Self.removed: .dropped])
    }

    @Test(
        "A test that calls nothing but an empty measure is no sign that its file moved",
        arguments: [
            ("self.measure { }", ChangeClass.dropped),
            ("measure(metrics: [XCTClockMetric()]) {\n// Code.\n}", .dropped),
            ("let count = 3", .dropped), ("measure { _ = total() }", .silenced), ("run()", .silenced),
        ]
    )
    func templateTest(body: String, expected: ChangeClass) throws {
        let performance = "extension ATests { func testPerformanceExample() throws { \(body) } }"
        let old = Self.suite("final class ATests: XCTestCase", more: performance)
        let template = old.replacingOccurrences(of: "XCTAssertEqual(total(), 3)", with: "")
        #expect(try Self.classes(base: [Self.path: old], head: ["Example/ExampleTests/ATests.swift": template])
            == [Self.removed: expected, "LibTests.ATests/testPerformanceExample": expected])
    }

    @Test("A file moved to where a target may hold it is no evidence")
    func movedIntoTarget() throws {
        let text = Self.xctest[Self.path] ?? ""
        let base = Self.dynamicManifest(".testTarget(name: \"LibTests\")").merging(Self.xctest) { $1 }
        func head(_ targets: String, _ path: String) -> Tree {
            Self.dynamicManifest(targets).merging([path: text]) { $1 }
        }
        let other = ".testTarget(name: \"OtherTests\")"
        let moved = "Modules/Lib/Tests/ATests.swift"
        for targets in [
            ".testTarget(name: \"LibTests\", path: \"Modules/Lib/Tests\")",
            "\(other), .testTarget(name: \"LibTests\", path: root + \"/Tests\")",
        ] {
            #expect(try Self.classes(base: base, head: head(targets, moved)) == [Self.removed: .dropped])
        }
        #expect(try Self.classes(base: base, head: head(other, "Disabled/ATests.swift")) == [Self.removed: .silenced])
        // A static manifest's target that leaves the file out may share its directory with one that doesn't.
        let excluding = Self.manifest(
            targets: ".target(name: \"Tools\", path: \"Tools\", exclude: [\"ATests.swift\"])"
        )
        #expect(try Self.classes(base: Self.xctest, head: ["Package.swift": excluding, "Tools/ATests.swift": text])
            == [Self.removed: .dropped])
    }
}
