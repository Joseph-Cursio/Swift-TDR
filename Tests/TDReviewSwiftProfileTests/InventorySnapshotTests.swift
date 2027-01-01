import Foundation
import TDReviewCore
import TDReviewSwiftProfile
import Testing

@Suite("Inventory snapshot: undiscovered candidates and support items (D6, D9)")
struct InventorySnapshotTests {
    private func snapshot(_ source: String, path: String = "Tests/LedgerTests/T.swift") -> InventorySnapshot {
        SwiftTestInventory.snapshot(of: [SourceFile(path: path, contents: source)])
    }

    private func supportTexts(_ source: String) -> [String] {
        snapshot(source).supportItems.map(\.text)
    }

    // MARK: Files and modules

    @Test("Only Swift files under Tests/<Target>/ are read, and the target names the module")
    func fileFilter() {
        let test = "@Test func t() {}"
        let result = SwiftTestInventory.snapshot(of: [
            SourceFile(path: "Tests/LedgerTests/Deep/A.swift", contents: test),
            SourceFile(path: "Tests/OtherTests/B.swift", contents: test),
            SourceFile(path: "Sources/Ledger/C.swift", contents: test),
            SourceFile(path: "Tests/D.swift", contents: test),
            SourceFile(path: "Tests/LedgerTests/snapshot.txt", contents: test),
        ])
        #expect(result.entries.map(\.file) == ["Tests/LedgerTests/Deep/A.swift", "Tests/OtherTests/B.swift"])
        #expect(result.entries.map(\.key.module) == ["LedgerTests", "OtherTests"])
    }

    @Test("Collisions are resolved across files (ID-3)")
    func collisions() {
        let result = SwiftTestInventory.snapshot(of: [
            SourceFile(path: "Tests/LedgerTests/B.swift", contents: "@Test private func rounds() {}"),
            SourceFile(path: "Tests/LedgerTests/A.swift", contents: "@Test private func rounds() {}"),
        ])
        #expect(result.entries.map(\.key.tieBreakerFile) == ["Tests/LedgerTests/A.swift", "Tests/LedgerTests/B.swift"])
        #expect(result.entries.allSatisfy { $0.flags.contains(.locationDependent) })
    }

    @Test("The snapshot does not depend on file order (NFR-1)")
    func deterministic() {
        let files = [
            SourceFile(
                path: "Tests/LedgerTests/A.swift",
                contents: "let a = 1\nstruct S { @Test func t() {} func h() {} }"
            ),
            SourceFile(path: "Tests/LedgerTests/B.swift", contents: "let b = 2\n@Suite struct R { func g() {} }"),
        ]
        #expect(SwiftTestInventory.snapshot(of: files) == SwiftTestInventory.snapshot(of: files.reversed()))
    }

    @Test("A package walk reads Tests/ and returns the same entries as the snapshot")
    func packageWalk() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("td-review-snapshot-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let target = root.appendingPathComponent("Tests/LedgerTests", isDirectory: true)
        try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
        try "@Suite struct S { @Test func t() {} func helper() {} }"
            .write(to: target.appendingPathComponent("A.swift"), atomically: true, encoding: .utf8)

        let walked = try SwiftTestInventory.snapshot(ofPackageAt: root)
        #expect(walked.entries.map(\.key.description) == ["LedgerTests.S/t()"])
        #expect(walked.undiscovered.map(\.key.description) == ["LedgerTests.S/helper()"])
        #expect(walked.supportItems.allSatisfy { $0.file == "Tests/LedgerTests/A.swift" })
    }

    // MARK: Undiscovered candidates (D6)

    @Test("XCTest: no-parameter instance methods not named test*, minus overrides and lifecycle methods")
    func xctestCandidates() {
        let result = snapshot("""
        import XCTest
        final class LedgerXCTests: XCTestCase {
            override func setUp() {}
            override func tearDown() {}
            func setUpWithError() throws {}
            func tearDownWithError() throws {}
            func invokeTest() {}
            override func record(_ issue: XCTIssue) {}
            func testBalance() { XCTAssertEqual(1, 1) }
            func DISABLED_testTotal() { XCTAssertEqual(total, 3) }
            func xtestEmpty() {}
            func helper(value: Int) {}
            static func makeFixture() {}
        }
        """)
        #expect(result.entries.map(\.key.name) == ["testBalance"])
        #expect(result.undiscovered.map(\.key.description) == [
            "LedgerTests.LedgerXCTests/DISABLED_testTotal",
            "LedgerTests.LedgerXCTests/xtestEmpty",
        ])
        let disabled = result.undiscovered.first
        #expect(disabled?.isEmptyBody == false)
        #expect(disabled?.file == "Tests/LedgerTests/T.swift")
        #expect(result.undiscovered.last?.isEmptyBody == true)
    }

    @Test("Swift Testing: functions without @Test in a type with @Test members or an @Suite attribute")
    func swiftTestingCandidates() {
        let result = snapshot("""
        struct ImpliedSuite {
            @Test func active() {}
            func formatsZero() { #expect(format(0) == "0") }
            func rounds(value: Int) {}
        }
        @Suite struct ExplicitSuite {
            func pending() {}
        }
        struct PlainHelpers {
            func helper() {}
            struct Nested { @Test func t() {} }
        }
        func freeHelper() {}
        """)
        #expect(result.undiscovered.map(\.key.description) == [
            "LedgerTests.ExplicitSuite/pending()",
            "LedgerTests.ImpliedSuite/formatsZero()",
            "LedgerTests.ImpliedSuite/rounds(value:)",
        ])
        #expect(result.undiscovered.map(\.bodyHash).allSatisfy { !$0.isEmpty })
    }

    @Test("A candidate's body hash equals the hash the same body has as a test")
    func candidateHashMatchesTest() throws {
        let base = snapshot("struct S { @Test func formatsZero() { #expect(format(0) == \"0\") } }")
        let head = snapshot("struct S { @Test func other() {} func formatsZero() { #expect(format(0) == \"0\") } }")
        let test = try #require(base.entries.first)
        let candidate = try #require(head.undiscovered.first)
        #expect(test.bodyHash == candidate.bodyHash)
    }

    // MARK: Support items (D9)

    @Test("Helpers, stored properties, setUp, init and globals are support items; tests are not")
    func declarations() {
        let result = snapshot("""
        import Testing
        import XCTest

        let sharedRate = 0.5
        func makeLedger() -> Ledger { Ledger() }

        final class LedgerXCTests: XCTestCase {
            var ledger: Ledger!
            override func setUp() { ledger = Ledger() }
            func testBalance() { XCTAssertEqual(ledger.balance, 0) }
        }

        struct FormatterTests {
            let formatter = Formatter()
            init() { }
            @Test func formats() { #expect(formatter.format(1) == "1") }
        }
        """)
        let items = result.supportItems.map { "\($0.kind.rawValue) \($0.suitePath.joined(separator: ".")): \($0.text)" }
        #expect(items == [
            "declaration : func makeLedger ( ) -> Ledger { Ledger ( ) }",
            "declaration : let sharedRate = 0.5",
            "declaration FormatterTests: init ( ) { }",
            "declaration FormatterTests: let formatter = Formatter ( )",
            "declaration LedgerXCTests: override func setUp ( ) { ledger = Ledger ( ) }",
            "declaration LedgerXCTests: var ledger : Ledger !",
            "suite-attributes LedgerXCTests: : XCTestCase",
        ])
        #expect(result.supportItems.allSatisfy { $0.module == "LedgerTests" && $0.file == "Tests/LedgerTests/T.swift" })
    }

    @Test("Suite attributes: the attribute list plus the inheritance clause, only when either is present")
    func suiteAttributes() {
        let result = snapshot("""
        @Suite(.serialized) struct SerialTests {
            @Test func t() {}
        }
        struct ShellTests: Sendable {
            @Test func u() {}
        }
        struct BareTests {
            @Test func v() {}
        }
        """)
        let attributes = result.supportItems.filter { $0.kind == .suiteAttributes }
        #expect(attributes.map(\.suitePath) == [["SerialTests"], ["ShellTests"]])
        #expect(attributes.map(\.text) == ["@ Suite ( . serialized )", ": Sendable"])
    }

    @Test("A suite's display name is not a change (D7, D9): its attributes read as without one, or as none")
    func suiteDisplayName() {
        let attributes = [
            "@Suite(.serialized)", "@Testing.Suite(\"Old\", .serialized)", "@Suite(\"Old name\")",
            "@MainActor @Suite(\"Old\", .serialized, .tags(.slow))",
            "@MainActor @Suite(.serialized, .tags(.slow))", "@Suite(named(\"Old\"))",
        ]
        let texts = attributes.map { attribute in
            supportTexts("\(attribute) struct Tests { @Test func t() {} }")
        }
        #expect(texts[0] == ["@ Suite ( . serialized )"] && texts[1] == ["@ Testing . Suite ( . serialized )"])
        #expect(texts[2].isEmpty)
        #expect(texts[3] == ["@ MainActor @ Suite ( . serialized , . tags ( . slow ) )"] && texts[4] == texts[3])
        #expect(texts[5] == ["@ Suite ( named ( \" Old \" ) )"])
        for bare in ["@Suite", "@Suite()", "@Testing.Suite"] {
            #expect(supportTexts("\(bare) struct Tests { @Test func t() {} }").isEmpty)
        }
        #expect(supportTexts("@MainActor @Suite struct Tests { @Test func t() {} }") == ["@ MainActor"])
    }

    @Test("Imports and bare type shells are not items; nested types recurse")
    func shellsAndNesting() {
        #expect(supportTexts("import Testing\nstruct Empty {}\nenum Namespace { struct Inner {} }").isEmpty)
        let nested = snapshot("enum Fixtures { struct Amounts { static let zero = 0 } }").supportItems
        #expect(nested.map(\.suitePath) == [["Fixtures", "Amounts"]])
        #expect(nested.map(\.text) == ["static let zero = 0"])
    }

    @Test("Formatting and comments do not change a support item")
    func normalised() {
        #expect(supportTexts("let rate = 0.5") == supportTexts("let  rate =\n  0.5 // tuned"))
        #expect(supportTexts("let rate = 0.5") != supportTexts("let rate = 0.25"))
    }

    @Test("Declarations under #if carry their condition")
    func ifConfigCondition() {
        let texts = supportTexts("""
        #if os(macOS)
        let platform = "mac"
        #else
        let platform = "other"
        #endif
        """)
        #expect(texts == [
            #"#if os ( macOS ) #else let platform = " other ""#,
            #"#if os ( macOS ) let platform = " mac ""#,
        ])
    }

    @Test("Protocols and other declarations are single items; their requirements are never tests")
    func protocolsAndOthers() {
        let result = snapshot("""
        protocol Fixture { func testRequirement() }
        typealias Amount = Int
        enum Mode { case fast, slow }
        """)
        #expect(result.entries.isEmpty)
        #expect(result.supportItems.map(\.text) == [
            "protocol Fixture { func testRequirement ( ) }",
            "typealias Amount = Int",
            "case fast , slow",
        ])
    }
}
