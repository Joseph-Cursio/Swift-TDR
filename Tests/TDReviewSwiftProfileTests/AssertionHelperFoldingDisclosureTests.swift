import Foundation
import TDReviewCore
import TDReviewSwiftProfile
import Testing

/// E106: what folding leaves alone (`td-review inventory`, the inventory JSON), its disclosures, and
/// NFR-1's determinism of the fold.
@Suite("Assertion helpers: unchanged pieces and determinism (E106)")
struct AssertionHelperFoldingDisclosureTests {
    @Test("td-review inventory never folds: no fold, the helper stays a support item, no note, no fold key in JSON")
    func inventoryDoesNotFold() throws {
        let sources = [SourceFile(path: FoldFixture.mathPath, contents: FoldFixture.mathTests())]
        let plain = SwiftTestInventory.snapshot(of: sources)
        #expect(plain.entries.allSatisfy { $0.fold == nil && !$0.flags.contains(.foldedHelper) })
        #expect(plain.supportItems.contains { $0.names == ["check"] })
        #expect(plain.notes.isEmpty)
        let folded = FoldFixture.snapshot([FoldFixture.mathPath: FoldFixture.mathTests()])
        #expect(!folded.supportItems.contains { $0.names == ["check"] })
        #expect(folded.notes == ["assertion helpers counted in their calling tests' bodies: 1 (E106)"])
        let one = try #require(folded.entries.first { $0.key.name == "testOne" })
        let raw = try #require(plain.entries.first { $0.key.name == "testOne" })
        #expect(one.bodyHash == raw.bodyHash)
        #expect(one.fold?.hash != raw.bodyHash)
        let json = try #require(String(bytes: JSONEncoder().encode(one), encoding: .utf8))
        #expect(!json.contains("\"fold\""))
        #expect(try JSONDecoder().decode(InventoryEntry.self, from: Data(json.utf8)).fold == nil)
    }

    @Test("The note and the reason carry no deny-listed wording (FI-9) and reach the classification header")
    func disclosureWording() {
        let edited = FoldFixture.mathTests("func check(_ value: Int) { XCTAssertEqual(value * 2, 5) }")
        let result = FoldFixture.classifyMath(FoldFixture.mathTests(), edited)
        let note = "assertion helpers counted in their calling tests' bodies: 1 (E106)"
        #expect(result.disclosures.contains(note))
        #expect(DenyList.violations(in: note).isEmpty)
        #expect(DenyList.violations(in: ChangeClassifier.foldReason(helper: "MathTests.check")).isEmpty)
    }

    @Test("NFR-1: two runs agree; the fold, its hash and its helper order do not depend on file or declaration order")
    func determinism() throws {
        let files = [
            "Tests/AppTests/A.swift": """
                import XCTest
                final class MathTests: XCTestCase {
                    func testOne() { checkB(2); checkA(2) }
                }
                """,
            "Tests/AppTests/B.swift": """
                import XCTest
                extension MathTests {
                    func checkB(_ value: Int) { XCTAssertEqual(value * 2, 4) }
                    func checkA(_ value: Int) { XCTAssertEqual(value + 2, 4) }
                }
                """,
        ]
        let forward = FoldFixture.sources(files)
        let first = SwiftTestInventory.snapshots(base: forward, head: forward)
        let reversed = SwiftTestInventory.snapshots(base: forward.reversed(), head: forward.reversed())
        #expect(first.base == reversed.base)
        #expect(first.head == reversed.head)
        let entry = try #require(first.head.entries.first)
        #expect(entry.fold?.helpers.map(\.name) == ["MathTests.checkA", "MathTests.checkB"])
        let swapped = files.mapValues { text in
            text.replacingOccurrences(of: "func checkB(_ value: Int) { XCTAssertEqual(value * 2, 4) }\n", with: "")
                .replacingOccurrences(
                    of: "func checkA(_ value: Int) { XCTAssertEqual(value + 2, 4) }",
                    with: "func checkA(_ value: Int) { XCTAssertEqual(value + 2, 4) }\n        "
                        + "func checkB(_ value: Int) { XCTAssertEqual(value * 2, 4) }"
                )
        }
        let swappedEntry = try #require(FoldFixture.snapshot(swapped).entries.first)
        #expect(swappedEntry.fold?.hash == entry.fold?.hash)
        #expect(swappedEntry.fold?.body == entry.fold?.body)
        let edited = FoldFixture.mathTests("func check(_ value: Int) { XCTAssertEqual(value * 2, 5) }")
        let firstRun = FoldFixture.classifyMath(FoldFixture.mathTests(), edited)
        let secondRun = FoldFixture.classifyMath(FoldFixture.mathTests(), edited)
        #expect(firstRun == secondRun)
    }
}
