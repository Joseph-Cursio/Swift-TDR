@testable import TDReviewCore
import Testing

private typealias Fixture = FindingsFixture

private let failA = Outcome.fail(site: .assertion)

/// E117: a row CL-8 reclassifies keeps the links it was given as Modified-structural (WL-1).
@Suite("E117: the links of a reclassified row")
struct ClassifierContradictionLinkageTests {
    private static let hunk = Fixture.hunk("Sources/Lib/A.swift", 1, 4)

    /// A "structural" edit whose new version fails on the old code: CL-8 makes it assertive, and M5 matches.
    private static let contradicted = Fixture.row(
        .modifiedStructural, [.r00: .pass, .r10: .pass, .r01: failA, .r11: .pass], name: "edited()"
    )

    /// `rows` judged with a link from each to the one hunk, stored under its class as `SwiftLinkage` stores it.
    private static func evaluate(_ rows: [MatrixRow]) throws -> [MatrixRow] {
        let linkage = LinkageReport(
            state: .built,
            rows: rows.map { RowHunkLinks(key: $0.key, links: [Fixture.link(hunk)], changeClass: $0.changeClass) },
            moduleReach: ModuleReach(reach: ["LibTests": ["Lib"]])
        )
        return try Fixture.evaluate(rows, context: Fixture.context(linkage: linkage)).rows
    }

    @Test("It links to its hunk, and looks there")
    func keepsItsLinks() throws {
        let row = try #require(try Self.evaluate([Self.contradicted]).first)
        #expect(row.changeClass == .modifiedAssertive)
        #expect(row.verdict?.links.map(\.hunk) == [Self.hunk])
        #expect(row.verdict?.primaryFinding.whereToLook == [.hunk(Self.hunk, .static)])
    }

    @Test("It claims its hunk, so a new test that passes on the old code too stays a note (N3)")
    func claimsItsHunk() throws {
        let new = Fixture.row(.new, [.r01: .pass, .r11: .pass], name: "new()")
        let judged = try Self.evaluate([Self.contradicted, new])
        let verdict = try #require(judged.first { $0.key == new.key }?.verdict)
        #expect(verdict.primary == .n03)
        #expect(verdict.level == .note)
    }

    @Test("It replaces a dropped test that links to the same hunk (X1r)")
    func replacesADroppedTest() throws {
        let dropped = Fixture.row(.dropped, [.r00: .pass, .r10: failA], name: "old()")
        let judged = try Self.evaluate([Self.contradicted, dropped])
        let verdict = try #require(judged.first { $0.key == dropped.key }?.verdict)
        #expect(verdict.primary == .x1r)
        #expect(verdict.primaryFinding.links.replacement == [Self.contradicted.key])
    }

    @Test("No other class reads another's links")
    func otherClassesKeepApart() {
        let key = Fixture.key("t()")
        let linkage = { (stored: ChangeClass) in
            LinkageReport(
                state: .built, rows: [RowHunkLinks(key: key, links: [Fixture.link(Self.hunk)], changeClass: stored)]
            )
        }
        for stored in ChangeClass.allCases {
            for asked in ChangeClass.allCases {
                let isFound = !linkage(stored).links(of: RowIdentity(key: key), changeClass: asked).isEmpty
                let isReclassified = stored == .modifiedStructural && asked == .modifiedAssertive
                #expect(isFound == (stored == asked || isReclassified), "\(stored) read as \(asked)")
            }
        }
    }
}
