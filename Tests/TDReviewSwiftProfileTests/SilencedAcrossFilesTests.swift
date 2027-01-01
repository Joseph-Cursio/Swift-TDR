import Foundation
import TDReviewCore
import TDReviewSwiftProfile
import Testing

/// D6, D21, D25: a test that stops running because of another file reads Silenced, not Dropped, and not as a test:
/// a superclass of another target, a manifest's literal `exclude:`, a file moved out of every target, and a class
/// renamed as it stops being an XCTestCase.
@Suite("Tests silenced by what other files say (D6, D21, D25)")
struct SilencedAcrossFilesTests {
    typealias Tree = [String: String]

    static let test = "LibTests.ATests/testTotal"
    static let path = "Tests/LibTests/ATests.swift"

    static func suite(_ declaration: String, imports: String = "Support", more: String = "") -> String {
        """
        import XCTest
        import \(imports)
        @testable import Lib
        \(declaration) {
            func testTotal() { XCTAssertEqual(total(), 3) }
        }
        \(more)
        """
    }

    static func manifest(
        targets: String = "", exclude: String = "", tests: String? = nil, products: String = "\"Lib\""
    ) -> String {
        let testTarget = tests ?? ".testTarget(name: \"LibTests\", dependencies: [\"Lib\", \"Support\"]\(exclude)),"
        return """
            // swift-tools-version: 6.0
            import PackageDescription
            let package = Package(
                name: "Lib", products: [.library(name: "Lib", targets: [\(products)])],
                targets: [.target(name: "Lib"), .target(name: "Support"), \(testTarget) \(targets)]
            )
            """
    }

    /// The package around the test file; `files` add to it and replace.
    private static func tree(_ files: Tree) -> Tree {
        ["Package.swift": manifest(), "Sources/Lib/Lib.swift": "func total() -> Int { 3 }"].merging(files) { $1 }
    }

    static func result(base: Tree, head: Tree) throws -> ClassificationResult {
        let (before, after) = (tree(base), tree(head))
        let fixture = try PackageRepositoryFixture()
        defer { fixture.remove() }
        for (file, text) in before { try fixture.write(file, text) }
        let baseCommit = try fixture.commit("base")
        for file in before.keys where after[file] == nil { try fixture.delete(file) }
        for (file, text) in after { try fixture.write(file, text) }
        return try SwiftClassification.classify(
            repository: fixture.repository, base: baseCommit, head: try fixture.commit("head"), packagePrefix: ""
        )
    }

    /// Each row's key and class; Silenced only as `no-longer-discoverable`.
    static func classes(base: Tree, head: Tree) throws -> [String: ChangeClass] {
        let rows = try result(base: base, head: head).rows
        for row in rows where row.changeClass == .silenced {
            #expect(row.silenceMarkers == ["no-longer-discoverable"])
        }
        return Dictionary(uniqueKeysWithValues: rows.map { ($0.key.description, $0.changeClass) })
    }

    // MARK: - A superclass in another target (D21)

    /// `ATests: XCTestCase` becomes `ATests: Fixture` with `Fixture` declared in these files.
    static func superclassChange(_ files: Tree, imports: String = "Support", name: String = "Fixture") throws
        -> ChangeClass? {
        try classes(
            base: files.merging([path: suite("final class ATests: XCTestCase", imports: imports)]) { $1 },
            head: files.merging([path: suite("final class ATests: \(name)", imports: imports)]) { $1 }
        )[test]
    }

    @Test(
        "A superclass of the package that is no XCTestCase silences the class's tests",
        arguments: [
            "open class Fixture {}", "open class Fixture: NSObject {}", "public protocol Fixture {}",
            "public typealias Fixture = Plain\nopen class Plain {}",
            "open class Middle {}\nopen class Fixture: Middle {}",
        ]
    )
    func plainSuperclass(support: String) throws {
        #expect(try Self.superclassChange(["Sources/Support/Fixture.swift": support]) == .silenced)
    }

    @Test("Its chain is followed into other files, and into the targets those import")
    func plainChain() throws {
        #expect(try Self.superclassChange([
            "Sources/Support/Fixture.swift": "import Lib\nopen class Fixture: Middle {}",
            "Sources/Support/Middle.swift": "import Lib\nopen class Middle: Lib.Root {}",
            "Sources/Lib/Root.swift": "open class Root {}",
        ]) == .silenced)
        let qualified = ["Sources/Support/Fixture.swift": "open class Fixture {}"]
        #expect(try Self.superclassChange(qualified, name: "Support.Fixture") == .silenced)
    }

    @Test(
        "A superclass that is, or may be, an XCTestCase keeps the tests",
        arguments: [
            "import XCTest\nopen class Fixture: XCTestCase {}",
            "import XCTest\nopen class Middle: XCTestCase {}\nopen class Fixture: Middle {}",
            "import XCTest\npublic typealias Fixture = XCTestCase",
            // It leaves the package.
            "import Snapshots\nopen class Fixture: SnapshotCase {}",
            // Declared nowhere, or where the test file can't see it.
            "open class Other { open class Fixture {} }", "private class Fixture {}",
            "#if os(Linux)\nopen class Fixture {}\n#else\nopen class Fixture: XCTestCase {}\n#endif",
        ]
    )
    func testSuperclass(support: String) throws {
        #expect(try Self.superclassChange(["Sources/Support/Fixture.swift": support]) == .supportAffected)
    }

    @Test("Two targets that declare the name differently, or one the file doesn't import, settle nothing")
    func ambiguousSuperclass() throws {
        let files = [
            "Sources/Support/Fixture.swift": "import XCTest\nopen class Fixture: XCTestCase {}",
            "Sources/Lib/Fixture.swift": "open class Fixture {}",
        ]
        #expect(try Self.superclassChange(files) == .supportAffected)
        let elsewhere = ["Sources/Support/Fixture.swift": "open class Fixture {}"]
        #expect(try Self.superclassChange(elsewhere, imports: "Snapshots") == .supportAffected)
    }

    @Test("A superclass that stops being an XCTestCase in its own target silences the tests of every subclass")
    func superclassEdited() throws {
        let tests = [Self.path: Self.suite("final class ATests: Fixture")]
        let file = "Sources/Support/Fixture.swift"
        let classes = try Self.classes(
            base: tests.merging([file: "import XCTest\nopen class Fixture: XCTestCase {}"]) { $1 },
            head: tests.merging([file: "open class Fixture {}"]) { $1 }
        )
        #expect(classes == [Self.test: .silenced])
    }

    @Test("So does one in another test target, and not one in a test target that the file doesn't import")
    func superclassEditedInTestTarget() throws {
        let file = "Tests/BaseTests/Fixture.swift"
        let manifest = Self.manifest(targets: ".testTarget(name: \"BaseTests\")")
        for (imports, expected) in [("BaseTests", ChangeClass.silenced), ("Snapshots", .unchanged)] {
            let tests = [
                "Package.swift": manifest, Self.path: Self.suite("final class ATests: Fixture", imports: imports),
            ]
            #expect(try Self.classes(
                base: tests.merging([file: "import XCTest\nopen class Fixture: XCTestCase {}"]) { $1 },
                head: tests.merging([file: "open class Fixture {}"]) { $1 }
            ) == [Self.test: expected])
        }
    }

    @Test("A class whose superclass was never an XCTestCase is no test class at either revision")
    func neverATestClass() throws {
        let other = "final class BTests: Fixture { func testB() { XCTAssertEqual(total(), 4) } }"
        let support = ["Sources/Support/Fixture.swift": "open class Fixture {}"]
        let classes = try Self.classes(
            base: support.merging([Self.path: Self.suite("final class ATests: XCTestCase", more: other)]) { $1 },
            head: support.merging([Self.path: Self.suite("final class ATests: Fixture", more: other)]) { $1 }
        )
        #expect(classes == [Self.test: .silenced])
    }

    @Test("The note counts an assumed class whose superclass was found to be an XCTestCase, as before")
    func noteUnchanged() throws {
        let support = ["Sources/Support/Fixture.swift": "import XCTest\nopen class Fixture: XCTestCase {}"]
        let result = try Self.result(
            base: support.merging([Self.path: Self.suite("final class ATests: XCTestCase")]) { $1 },
            head: support.merging([Self.path: Self.suite("final class ATests: Fixture")]) { $1 }
        )
        let note = "assumed XCTestCase subclasses (superclass outside the target): 1 class (D21)"
        #expect(result.disclosures.contains(note))
    }

    // MARK: - A manifest that is not static (D25)

    /// The targets are a variable, so the manifest is not static, though each target call is literal.
    private static func dynamic(_ testTarget: String) -> Tree {
        let text = """
            // swift-tools-version: 6.0
            import PackageDescription
            let targets: [Target] = [.target(name: "Lib"), \(testTarget)]
            let package = Package(name: "Lib", targets: targets)
            """
        return ["Package.swift": text, path: suite("final class ATests: XCTestCase")]
    }

    @Test(
        "A file that a literal exclude: or resources: takes out of its target silences its tests",
        arguments: [
            ("exclude: [\"ATests.swift\"]", ChangeClass.silenced), ("exclude: [\"./ATests.swift\"]", .silenced),
            ("resources: [.copy(\"ATests.swift\")]", .silenced),
            // Not a literal list, or not this file.
            ("exclude: [\"ATests.swift\"] + more", .supportAffected),
            ("exclude: [\"ATests.swift\", name]", .supportAffected),
            ("exclude: [\"Other\"]", .supportAffected), ("resources: [.process(\".\")]", .supportAffected),
        ]
    )
    func literalExclude(argument: String, expected: ChangeClass) throws {
        let base = Self.dynamic(".testTarget(name: \"LibTests\")")
        let head = Self.dynamic(".testTarget(name: \"LibTests\", \(argument))")
        #expect(try Self.classes(base: base, head: head)[Self.test] == expected)
    }

    // MARK: - A file that leaves every target (D6)

    static let xctest = [path: suite("final class ATests: XCTestCase")]
    static let removed = "LibTests.ATests/testTotal"

    @Test("A test file moved out of every target silences its tests, those edited on the way too")
    func movedOut() throws {
        #expect(try Self.classes(base: Self.xctest, head: ["Disabled/ATests.swift": Self.xctest[Self.path] ?? ""])
            == [Self.removed: .silenced])
        let more = "extension ATests { func testMore() { XCTAssertEqual(total(), 5) } }"
        let two = Self.suite("final class ATests: XCTestCase", more: more)
        let edited = two.replacingOccurrences(of: "3)", with: "4)")
        #expect(try Self.classes(base: [Self.path: two], head: ["Disabled/ATests.swift": edited])
            == [Self.removed: .silenced, "LibTests.ATests/testMore": .silenced])
    }

    @Test("A target removed with its file moved out is silenced, and one whose file stayed is dropped")
    func movedWithItsTarget() throws {
        let manifest = ["Package.swift": Self.manifest(tests: "")]
        let text = Self.xctest[Self.path] ?? ""
        #expect(try Self.classes(base: Self.xctest, head: manifest.merging(["Disabled/ATests.swift": text]) { $1 })
            == [Self.removed: .silenced])
        for kept in [text, text + "\n// Later.\n"] {
            #expect(try Self.classes(base: Self.xctest, head: manifest.merging([Self.path: kept]) { $1 })
                == [Self.removed: .dropped])
        }
    }

    @Test("A deleted test is dropped when the file elsewhere is no copy of its own that is new")
    func notMovedOut() throws {
        let text = Self.xctest[Self.path] ?? ""
        // There already, with the same text or the same test.
        for before in [text, text + "\n// Old.\n"] {
            let old = ["Disabled/ATests.swift": before]
            #expect(try Self.classes(base: Self.xctest.merging(old) { $1 }, head: ["Disabled/ATests.swift": text])
                == [Self.removed: .dropped])
        }
        let heads = [
            // Another file name, another test, production code, or another package's test.
            ["Disabled/Other.swift": text], ["Disabled/ATests.swift": "import XCTest\nclass B: XCTestCase {}"],
            ["Sources/Lib/ATests.swift": text],
            ["Tools/Package.swift": "// swift-tools-version: 6.0", "Tools/Tests/ToolTests/ATests.swift": text],
        ]
        for head in heads {
            #expect(try Self.classes(base: Self.xctest, head: head) == [Self.removed: .dropped])
        }
    }

    // MARK: - A class renamed as it stops being an XCTestCase (D6)

    @Test("A class renamed, or moved to another target, as it stops being an XCTestCase silences its tests")
    func renamedClass() throws {
        #expect(try Self.classes(base: Self.xctest, head: [Self.path: Self.suite("final class LedgerChecks")])
            == [Self.removed: .silenced])
        // Its list of tests for Linux names the test, and runs nothing.
        let list = "extension LedgerChecks { static let allTests = [(\"testTotal\", testTotal)] }"
        #expect(try Self.classes(
            base: Self.xctest, head: [Self.path: Self.suite("final class LedgerChecks", more: list)]
        ) == [Self.removed: .silenced])
        let targets = ["Package.swift": Self.manifest(targets: ".testTarget(name: \"MoreTests\")")]
        let head = targets.merging(["Tests/MoreTests/ATests.swift": Self.suite("final class ATests")]) { $1 }
        #expect(try Self.classes(base: targets.merging(Self.xctest) { $1 }, head: head) == [Self.removed: .silenced])
    }

    @Test("A class renamed as it takes a superclass of the package that is no XCTestCase silences its tests (D21)")
    func renamedWithPlainSuperclass() throws {
        let support = ["Sources/Support/Fixture.swift": "open class Fixture {}"]
        #expect(try Self.classes(
            base: support.merging(Self.xctest) { $1 },
            head: support.merging([Self.path: Self.suite("final class Checks: Fixture")]) { $1 }
        ) == [Self.removed: .silenced])
    }

    @Test("A test that moved up into its class's new superclass, no XCTestCase, is silenced (SW-7)")
    func movedUp() throws {
        let head = Self.suite("class Shared", more: "final class ATests: Shared {}")
        #expect(try Self.classes(base: Self.xctest, head: [Self.path: head]) == [Self.removed: .silenced])
    }

    @Test("A method like a deleted test is no evidence when it is called, edited, not new, or its class is still there")
    func notRenamed() throws {
        let edited = Self.suite("struct Checks").replacingOccurrences(of: "3)", with: "4)")
        let heads = [
            edited, Self.suite("struct Checks", more: "func runChecks() { Checks().testTotal() }"),
            Self.suite("struct Checks", more: "final class ATests: XCTestCase {}"),
            Self.suite("extension String"),
        ]
        for head in heads {
            #expect(try Self.classes(base: Self.xctest, head: [Self.path: head])[Self.removed] == .dropped)
        }
        let copy = "struct Checks { func testTotal() { XCTAssertEqual(total(), 3) } }"
        #expect(try Self.classes(
            base: [Self.path: Self.suite("final class ATests: XCTestCase", more: copy)], head: [Self.path: copy]
        ) == [Self.removed: .dropped])
    }
}
