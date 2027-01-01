import TDReviewCore
import Testing

/// D6 (#48): a file outside every target is evidence that its tests were silenced only when nothing builds it.
extension LinkedDirectoryOtherRulesTests {
    /// `testTotal`, with what else its class declares.
    private static func totals(_ more: String = "", expected: Int = 3) -> String {
        """
        import XCTest
        final class ATests: XCTestCase {
            func testTotal() { XCTAssertEqual(total(), \(expected)) }
            func testOther() { XCTAssertEqual(other(), 1) }
            \(more)
        }
        """
    }

    private static let copy = "func testCopy() { XCTAssertEqual(total(), 3) }"

    @Test("A file that another target builds by a link still runs, so its edited test isn't silenced")
    func movedOutAndLinkedElsewhere() throws {
        let (base, head) = (["Tests/T/ATests.swift": Self.totals()], ["Shared/ATests.swift": Self.totals(expected: 4)])
        let linked = try Self.analyze(base, head, links: ([:], ["Tests/U/Link": "../../Shared"]))
        #expect(Self.rows(linked)
            == ["T.ATests/testTotal dropped", "U.ATests/testOther unchanged", "U.ATests/testTotal new"])
        // Without the link nothing builds it.
        let moved = try Self.analyze(base, head, links: ([:], [:]))
        #expect(moved.rows.map(\.changeClass) == [.silenced, .silenced])
    }

    @Test("A link to the file itself, under another name, builds it too")
    func movedOutAndLinkedAsFile() throws {
        let result = try Self.analyze(
            ["Tests/T/ATests.swift": Self.totals(Self.copy)], ["Shared/ATests.swift": Self.totals()],
            links: ([:], ["Tests/T/Linked.swift": "../../Shared/ATests.swift"])
        )
        #expect(result.rows.filter { $0.changeClass != .unchanged }.map { "\($0.key.name) \($0.changeClass.rawValue)" }
            == ["testCopy dropped"])
    }

    @Test("A copy that another target built all along doesn't hide that a file left its target")
    func copyElsewhere() throws {
        let other = ["Tests/U/ATests.swift": Self.totals()]
        let result = try Self.analyze(
            other.merging(["Tests/T/ATests.swift": Self.totals()]) { $1 },
            other.merging(["Disabled/ATests.swift": Self.totals()]) { $1 },
            links: ([:], [:])
        )
        #expect(Self.rows(result) == [
            "T.ATests/testOther silenced", "T.ATests/testTotal silenced",
            "U.ATests/testOther unchanged", "U.ATests/testTotal unchanged",
        ])
    }

    @Test("A moved file that a link outside the targets leads to is one file", arguments: [Tree(), ["Old": "Disabled"]])
    func movedOutBesideLink(links: Tree) throws {
        let result = try Self.analyze(
            ["Tests/T/ATests.swift": Self.totals(Self.copy)], ["Disabled/ATests.swift": Self.totals()],
            links: ([:], links)
        )
        // One of the two tests with one body is gone.
        #expect(result.rows.map(\.changeClass.rawValue).sorted() == ["dropped", "silenced", "silenced"])
    }

    @Test("A file that was outside at base is no evidence when a link gives it another path")
    func linkToOldFile() throws {
        let parked = ["Disabled/ATests.swift": Self.totals()]
        let result = try Self.analyze(
            parked.merging(["Tests/T/ATests.swift": Self.totals()]) { $1 }, parked, links: ([:], ["Attic": "Disabled"])
        )
        #expect(result.rows.map(\.changeClass) == [.dropped, .dropped])
    }
}
