import TDReviewCore
import TDReviewSwiftProfile
import Testing

/// E146 (#108): a test file that imports another module in place of the one it did.
@Suite("E146: swapped imports")
struct ImportChangeTests {
    private static let path = "Tests/AppTests/PriceTests.swift"
    private static let helpers = "Tests/AppTests/Helpers.swift"
    private static let test = "@Test func adds() { #expect(total([1, 2]) == 3) }"

    private static func file(_ imports: String, _ code: String = test) -> String {
        "import Testing\n\(imports)\n\(code)\n"
    }

    private static func row(
        _ base: [String: String], _ head: [String: String], test: String = "AppTests/adds()"
    ) throws -> ClassifiedRow {
        try RevisionPairFixture.row(test, in: RevisionPairFixture.classify(base: base, head: head))
    }

    private static func row(_ base: String, _ head: String) throws -> ClassifiedRow {
        try row([path: file(base)], [path: file(head)])
    }

    @Test("An edit that can give a name another module's meaning", arguments: [
        ("import App", "import Fake"),
        ("@testable import App", "@testable import Fake"),
        ("import App\nimport Foundation", "import Foundation\nimport Fake"),
        ("import App", "#if DEBUG\nimport Fake\n#else\nimport App\n#endif"),
        (
            "#if os(Linux)\nimport Fake\n#else\nimport App\n#endif",
            "#if os(macOS)\nimport Fake\n#else\nimport App\n#endif"
        ),
        ("import App", "import App\nimport func Fake.total"),
        ("import App\nimport Fake", "import App\nimport Fake\nimport func Fake.total"),
        ("import App\nimport func Fake.total", "import App"),
        ("import App", "import struct App.Cart\nimport Fake"),
        ("import App\nimport Foundation", "#if DEBUG\nimport Fake\nimport Foundation\n#endif"),
        // A file compiles without a scoped import too, so its condition decides where the call goes.
        ("import App\n#if DEBUG\nimport func Fake.total\n#endif", "import App\nimport func Fake.total"),
    ])
    func redirected(before: String, after: String) throws {
        let row = try Self.row(before, after)
        #expect(row.changeClass == .supportAffected)
        #expect(row.supportCauses == [SupportCause(kind: .imports, path: Self.path)])
    }

    @Test("An edit that can't, or that the compiler would object to", arguments: [
        ("import App", "import App\nimport Foundation"),
        ("import App\nimport Foundation", "import App"),
        ("import App\nimport Foundation", "import Foundation\nimport App"),
        ("import App", "@testable import App"),
        ("import App", "#if canImport(App)\nimport App\n#endif"),
        ("import App\nimport UIKit", "#if os(iOS)\nimport App\nimport UIKit\n#endif"),
        ("import Foundation", "import struct Foundation.URL"),
        ("import struct Foundation.URL", "import Foundation"),
        ("import App", "import App // the shop"),
        ("import App", "#if canImport(App)\nimport App\n#endif\nimport Dispatch"),
        ("import struct Foundation.URL", "import Foundation\nimport Dispatch"),
        ("import XCTest\nimport App", "import App\nimport Foundation"),
        ("#if canImport(App)\nimport App\nimport Foundation\n#endif", "import App\nimport Foundation"),
        (
            "#if os(macOS)\nimport App\nimport Foundation\n#endif",
            "#if os(macOS) || os(Linux)\nimport App\nimport Foundation\n#endif"
        ),
        (
            "#if os(macOS)  ||  os(iOS)\nimport App\n#else\nimport Fake\n#endif",
            "#if os(macOS) || os(iOS)\nimport App\n#else\nimport Fake\n#endif"
        ),
    ])
    func harmless(before: String, after: String) throws {
        #expect(try Self.row(before, after).changeClass == .unchanged)
    }

    @Test("An edited test keeps the cause")
    func edited() throws {
        let edited = Self.test.replacing("== 3", with: "<= 3")
        let row = try Self.row([Self.path: Self.file("import App")], [Self.path: Self.file("import Fake", edited)])
        #expect(row.changeClass == .modifiedAssertive)
        #expect(row.supportCauses == [SupportCause(kind: .imports, path: Self.path)])
    }

    @Test("A renamed file is the same file; a test that moves to one that imports another module reaches that one")
    func moved() throws {
        let renamed = "Tests/AppTests/TotalTests.swift"
        let cause = [SupportCause(kind: .imports, path: renamed)]
        let row = try Self.row([Self.path: Self.file("import App")], [renamed: Self.file("import Fake")])
        #expect(row.changeClass == .supportAffected && row.supportCauses == cause && !row.isSupportReachedByMove)
        let other = "@Test func other() { #expect(Bool(true)) }"
        let moved = try Self.row(
            [Self.path: Self.file("import App", Self.test + other), renamed: Self.file("import Fake", "")],
            [Self.path: Self.file("import App", other), renamed: Self.file("import Fake")]
        )
        #expect(moved.changeClass == .supportAffected && moved.supportCauses == cause && moved.isSupportReachedByMove)
    }

    @Test("A helper's file: every test that may call the helper, and none for a private one or a file without any")
    func helperFile() throws {
        func changeClass(_ helper: String) throws -> ClassifiedRow {
            try Self.row(
                [Self.path: Self.file("import App"), Self.helpers: Self.file("import App", helper)],
                [Self.path: Self.file("import App"), Self.helpers: Self.file("import Fake", helper)]
            )
        }
        let shared = try changeClass("func sum() -> Int { total([1, 2]) }")
        #expect(shared.changeClass == .supportAffected)
        #expect(shared.supportCauses == [SupportCause(kind: .imports, path: Self.helpers)])
        #expect(try changeClass("private func sum() -> Int { total([1, 2]) }").changeClass == .unchanged)
        #expect(try changeClass("@Test func other() { #expect(total([]) == 0) }").changeClass == .unchanged)
    }

    @Test("A helper that moved to a file that imports another module, whether or not its old file is still there")
    func movedHelper() throws {
        let sum = "func sum() -> Int { total([1, 2]) }"
        for rest in ["func other() {}", nil] {
            func files(_ old: String?, _ new: String) -> [String: String] {
                var tree = ["Tests/AppTests/SumTests.swift": Self.file("", Self.test), Self.path: new]
                tree[Self.helpers] = old
                return tree
            }
            let row = try Self.row(
                files(Self.file("import App", sum + "\n" + (rest ?? "")), Self.file("import Fake", "func kept() {}")),
                files(rest.map { Self.file("import App", $0) }, Self.file("import Fake", "func kept() {}\n" + sum))
            )
            // That file's own imports are the ones it had.
            #expect(row.supportCauses == [SupportCause(kind: .helper, path: Self.path)])
            let same = try Self.row(
                files(Self.file("import App", sum), Self.file("import App", "func kept() {}")),
                files(nil, Self.file("import App", "func kept() {}\n" + sum))
            )
            #expect(same.changeClass == .unchanged)
        }
    }

    @Test("An `@_exported` import is every file's; a plain one in a file without helpers is its own")
    func exported() throws {
        func row(_ attribute: String) throws -> ClassifiedRow {
            try Self.row(
                [Self.path: Self.file(""), Self.helpers: "\(attribute)import App\n"],
                [Self.path: Self.file(""), Self.helpers: "\(attribute)import Fake\n"]
            )
        }
        #expect(try row("@_exported ").supportCauses == [SupportCause(kind: .imports, path: Self.helpers)])
        #expect(try row("").changeClass == .unchanged)
    }

    @Test("What a target exports is compared as a whole, whichever file exports it")
    func exportedElsewhere() throws {
        let (exports, other) = ("Tests/AppTests/Exports.swift", "Tests/AppTests/Other.swift")
        func causes(_ base: [String: String], _ head: [String: String]) throws -> [SupportCause] {
            let plain = [Self.path: Self.file("")]
            return try Self.row(plain.merging(base) { $1 }, plain.merging(head) { $1 }).supportCauses
        }
        let (app, fake) = ("@_exported import App\n", "@_exported import Fake\n")
        let inExports = [SupportCause(kind: .imports, path: exports)]
        #expect(try causes([Self.helpers: app], [exports: fake]) == inExports)
        #expect(try causes([Self.helpers: app], [Self.helpers: "\n", exports: fake]) == inExports)
        // The test's own file gives up what the target exports now, or takes over what it did.
        let own = [SupportCause(kind: .imports, path: Self.path)]
        #expect(try causes([Self.helpers: app], [Self.path: Self.file("import Fake")]) == own)
        #expect(try causes([Self.path: Self.file("import App")], [exports: fake]) == own)
        // The target exports what it did.
        let scoped = "@_exported import func App.total\n"
        #expect(try causes([Self.helpers: scoped], [exports: scoped]).isEmpty)
        #expect(try causes([Self.helpers: app, other: fake], [Self.helpers: fake, other: app]).isEmpty)
        #expect(try causes([Self.path: Self.file("import App")], [exports: app]).isEmpty)
    }

    @Test("An assertion helper that is read as part of its suite's tests, and moves to a file with another import")
    func movedFoldedHelper() throws {
        let suite = "struct S { @Test func adds() { expectThree() } }"
        let helper = "extension S { func expectThree() { #expect(total([1, 2]) == 3) } }"
        let (old, new) = (Self.helpers, "Tests/AppTests/More.swift")
        func causes(_ module: String) throws -> [SupportCause] {
            try Self.row(
                [
                    Self.path: Self.file("", suite), old: Self.file("import App", "func first() {}\n" + helper),
                    new: Self.file("import \(module)", "func second() {}"),
                ],
                [
                    Self.path: Self.file("", suite), old: Self.file("import App", "func first() {}"),
                    new: Self.file("import \(module)", "func second() {}\n" + helper),
                ],
                test: "AppTests.S/adds()"
            )
            .supportCauses
        }
        #expect(try causes("Fake") == [SupportCause(kind: .helper, path: new)])
        #expect(try causes("App").isEmpty)
    }

    @Test("An assertion helper that is read as part of its suite's tests")
    func foldedHelper() throws {
        let suite = "struct S { @Test func adds() { expectThree() } }"
        let helper = "extension S { func expectThree() { #expect(total([1, 2]) == 3) } }"
        let row = try Self.row(
            [Self.path: Self.file("", suite), Self.helpers: Self.file("import App", helper)],
            [Self.path: Self.file("", suite), Self.helpers: Self.file("import Fake", helper)],
            test: "AppTests.S/adds()"
        )
        #expect(row.changeClass == .supportAffected)
        #expect(row.supportCauses == [SupportCause(kind: .imports, path: Self.helpers)])
    }

    @Test("An inherited XCTest method goes by the file that declares it")
    func inherited() throws {
        let sub = "Tests/AppTests/SubTests.swift"
        let baseClass = "import XCTest\nclass Base: XCTestCase { func testAdds() { XCTAssertEqual(total([1, 2]), 3) } }"
        let subclass = "import XCTest\nfinal class Sub: Base {}"
        let row = try Self.row(
            [Self.path: "import App\n" + baseClass, sub: subclass],
            [Self.path: "import Fake\n" + baseClass, sub: subclass], test: "AppTests.Sub/testAdds"
        )
        #expect(row.supportCauses == [SupportCause(kind: .imports, path: Self.path)])
    }

    @Test("With --support-scope callgraph, only the tests that name the helper")
    func narrowed() throws {
        let tests = Self.file("import App", Self.test + "\n@Test func sums() { #expect(sum() == 3) }")
        let helper = "func sum() -> Int { total([1, 2]) }"
        let result = RevisionPairFixture.classify(
            base: [Self.path: tests, Self.helpers: Self.file("import App", helper)],
            head: [Self.path: tests, Self.helpers: Self.file("import Fake", helper)], supportScope: .callgraph
        )
        #expect(try RevisionPairFixture.row("AppTests/sums()", in: result).changeClass == .supportAffected)
        #expect(try RevisionPairFixture.row("AppTests/adds()", in: result).changeClass == .unchanged)
    }
}
