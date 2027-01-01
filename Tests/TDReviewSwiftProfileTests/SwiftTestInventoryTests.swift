import Foundation
import TDReviewCore
import TDReviewSwiftProfile
import Testing

@Suite("Static inventory (SW-12, SW-13)")
struct SwiftTestInventoryTests {
    private func inventory(_ source: String, file: String = "Tests/LedgerTests/T.swift") -> [InventoryEntry] {
        SwiftTestInventory.entries(inSource: source, file: file, module: "LedgerTests")
    }

    @Test("@Test functions at file scope, in suites and in nested types")
    func swiftTestingDiscovery() {
        let entries = inventory("""
        import Testing

        @Test func freeFunction() {}

        @Suite struct FormatterTests {
            @Test("Zero formats as 0.00") func formatsZeroAmount() { #expect(true) }
            func helper() {}

            struct Rounding {
                @Test func roundsHalfEven(value: Int) {}
            }
        }
        """)

        #expect(entries.map(\.key.description) == [
            "LedgerTests/freeFunction()",
            "LedgerTests.FormatterTests/formatsZeroAmount()",
            "LedgerTests.FormatterTests.Rounding/roundsHalfEven(value:)",
        ])
        #expect(entries.allSatisfy { $0.framework == "swift-testing" })
    }

    @Test("Tests in an extension take the extended type as their suite")
    func extensions() {
        let entries = inventory("""
        extension FormatterTests.Rounding {
            @Test func roundsDown(_ value: Int, to places: Int) {}
        }
        """)
        #expect(entries.map(\.key.description) == ["LedgerTests.FormatterTests.Rounding/roundsDown(_:to:)"])
    }

    @Test("test* methods on an XCTestCase subclass, without labels (SW-7)")
    func xctestDiscovery() {
        let entries = inventory("""
        import XCTest

        final class LedgerXCTests: XCTestCase {
            override func setUp() {}
            func testBalance() { XCTAssertEqual(1, 1) }
            func testWith(argument: Int) {}
            static func testStatic() {}
            func helperTest() {}
        }

        final class NotATestCase {
            func testNothing() {}
        }
        """)

        #expect(entries.map(\.key.description) == ["LedgerTests.LedgerXCTests/testBalance"])
        #expect(entries.first?.framework == "xctest")
    }

    @Test("Traits are kept, the display name is not, and arguments: marks a parameterised test")
    func traitsAndArguments() throws {
        let entries = inventory("""
        @Test("Display name", .disabled("flaky on CI"), .tags(.ledger)) func silenced() {}
        @Test(.timeLimit(.minutes(1)), arguments: [1, 2, 3]) func parameterised(value: Int) {}
        """)

        let silenced = try #require(entries.first)
        // ID-1, D7: a silencing trait is a trait (display text) and a silence marker (SW-15).
        #expect(silenced.traits == [#".disabled("flaky on CI")"#, ".tags(.ledger)"])
        #expect(silenced.silenceMarkers == ["disabled"])
        #expect(!silenced.isParameterized)

        let parameterised = try #require(entries.last)
        #expect(parameterised.isParameterized)
        #expect(parameterised.traits == [".timeLimit(.minutes(1))"])
    }

    @Test("Line spans cover the declaration")
    func spans() throws {
        let entry = try #require(inventory("""
        import Testing

        @Test
        func spansLines() {
            #expect(true)
        }
        """).first)
        #expect(entry.span == LineSpan(start: 3, end: 6))
    }

    @Test("Comments and whitespace do not change the body hash; a token edit does (SW-13)")
    func bodyHash() throws {
        let original = try #require(inventory("@Test func t() { #expect(f(1) == 2) }").first)
        let reformatted = try #require(inventory("""
        @Test func t() {
            // Comment added
            #expect( f(1)  ==  2 )
        }
        """).first)
        let loosened = try #require(inventory("@Test func t() { #expect(f(1) <= 2) }").first)

        #expect(original.bodyHash == reformatted.bodyHash)
        #expect(original.bodyHash != loosened.bodyHash)
    }

    @Test("Local functions and protocol requirements are not tests")
    func notTests() {
        let entries = inventory("""
        protocol P { func testRequirement() }
        @Test func outer() {
            func testLocal() {}
        }
        """)
        #expect(entries.map(\.key.name) == ["outer()"])
    }

    @Test("A package walk maps Tests/<Target> to modules and flags collisions (SW-5a)")
    func packageWalk() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("td-review-inventory-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let target = root.appendingPathComponent("Tests/LedgerTests", isDirectory: true)
        try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
        for file in ["A.swift", "B.swift"] {
            let url = target.appendingPathComponent(file)
            try "@Test private func rounds() {}".write(to: url, atomically: true, encoding: .utf8)
        }

        let entries = try SwiftTestInventory.entries(inPackageAt: root)

        #expect(entries.count == 2)
        #expect(entries.allSatisfy { $0.key.module == "LedgerTests" && $0.flags.contains(.locationDependent) })
        #expect(entries.map(\.file) == ["Tests/LedgerTests/A.swift", "Tests/LedgerTests/B.swift"])
    }
}
